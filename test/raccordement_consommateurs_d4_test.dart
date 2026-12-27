// ═══════════════════════════════════════════════════════════════════════════
//  §2 / §3 DE L'ARBITRAGE — TÉMOINS PERMANENTS DU RACCORDEMENT DÉCISIONNEL
//
//  CE QUE CE FICHIER PROUVE, ET QU'AUCUN AUTRE NE PROUVE
//  ─────────────────────────────────────────────────────────
//  A. ÉQUIVALENCE PROCESSUS PRINCIPAL / ISOLATE — l'isolate reçoit θ V6 et la
//     table §8.4 TRANSPORTÉS et rend la MÊME décision que le processus
//     principal sur la même course au même instant.
//  B. MINIMUM DE CINQ PARTANTS — son ORIGINE (profondeur du pari le plus
//     exigeant) et son EFFET mesuré : à 5 D4 statue, à 4 il refuse en NOMMANT
//     le motif `effectifInsuffisant`.
//  C. PROVENANCE DE LA DÉCISION — `deciderOuLire` lit la fiche T0 quand elle
//     existe et le PUBLIE. Sans fiche, il dit `instantSansFiche` : une
//     décision d'instant n'est JAMAIS présentée comme un T0.
//  D. AUCUN RECALCUL HISTORIQUE — une décision persistée survit à un
//     changement COMPLET de contexte (table, θ, activation D4).
//  E. D4 ACTIF / DÉSACTIVÉ — désactivé, le comportement historique est rendu
//     au caractère près ; activé, il CONSERVE un pari admissible et ABSTIENT
//     un pari sous son seuil, en nommant le seuil et la probabilité.
//  F. ÉLIGIBILITÉ NON CONTOURNÉE — D4 ne peut pas ouvrir un pari que l'offre
//     PMU ne propose pas, ni retirer le contrôle d'éligibilité.
//
//  ── STATUT DES VALEURS NUMÉRIQUES DE CE FICHIER ───────────────────────────
//  Les probabilités commentées « MESURÉ » sont des SORTIES du moteur relevées
//  en exécutant ce fichier. Ce sont des FIXTURES DÉTERMINISTES de
//  non-régression : elles prouvent que le raccordement produit bien la décision
//  attendue sur ces entrées, JAMAIS une performance réelle en course.
//
//  ── CE QU'AUCUN TEST ICI NE FAIT ──────────────────────────────────────────
//  Aucun test ne modifie un seuil pour obtenir une recommandation. Aucun ne
//  simule D4 par un drapeau propre au harnais : l'activation employée est celle
//  de la PRODUCTION (`kSeuilsD4Actifs`), et la désactivation passe par le
//  paramètre `seuilsActifs` du PRODUCTEUR — le seul chemin prévu au rejeu.
//  Aucun setter de production n'a été créé pour ce fichier : le point D
//  compare deux appels dont les CONTEXTES diffèrent, sans toucher à l'état
//  global de `IaMemoryService`.
// ═══════════════════════════════════════════════════════════════════════════

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:pronostic_hippique/models/zt_models.dart';
import 'package:pronostic_hippique/services/decision_persistee_course.dart';
import 'package:pronostic_hippique/services/eligibilite_pari_offre.dart';
import 'package:pronostic_hippique/services/ia_memory_models.dart'
    show SeuilsConfianceAdaptatifs;
import 'package:pronostic_hippique/services/ia_memory_service.dart';
import 'package:pronostic_hippique/services/recherche/decision_d4_course.dart'
    show ContexteD4, contexteD4PourCourse, deciderPari, deciderPariEnIsolate;
import 'package:pronostic_hippique/services/recherche/raccordement_seuils_d4.dart'
    show kEffectifMinimalDecisionnel, MotifIndisponibiliteDecision;
import 'package:pronostic_hippique/services/recherche/seuils_decisionnels_d4.dart';
import 'package:pronostic_hippique/services/recommandation_pari_service.dart'
    show
        RecommandationPari,
        cascadeRecommandation,
        regleNbNumerosPourTypePari;

// ─── Fabriques ──────────────────────────────────────────────────────────────

ZtPartant _p(int num, double score, String cote) => ZtPartant(
      numero: '$num',
      nom: 'CHEVAL $num',
      driver: 'DRIVER $num',
      entraineur: 'ENTRAINEUR $num',
      proprietaire: 'PROPRIETAIRE $num',
      gains: '10000',
      record: "1'15\"0",
      musique: '1a2a3a1a5a',
      cote: cote,
      ageSexe: 'H5',
      scoreIA: score,
      rang: num,
    );

/// Course ORDINAIRE déterministe : les scores et les cotes sont des ENTRÉES de
/// test explicites, jamais des données de production inventées.
ZtCourse _course({
  required List<double> scores,
  required List<String> cotes,
  required int numCourse,
}) =>
    ZtCourse(
      numCourse: numCourse,
      anchor: 'R1C$numCourse',
      nom: 'PRIX DE PREUVE',
      heure: '15:15',
      distance: '2400m',
      prix: '30000',
      type: 'Plat',
      piste: 'bon',
      categorie: '',
      isQuinte: false,
      isQuarte: false,
      isClassiqueSansMultiple: false,
      pronosticZt: const <int>[],
      partants: <ZtPartant>[
        for (int i = 0; i < scores.length; i++) _p(i + 1, scores[i], cotes[i])
      ],
      dateStr: '17022027',
    );

SeuilsConfianceAdaptatifs _seuils() => SeuilsConfianceAdaptatifs();

/// Décision par le chemin de PRODUCTION (`deciderPari`). [actifs] = `false`
/// n'emploie que le paramètre public du producteur pour rejouer le comportement
/// historique : aucun état global n'est modifié.
RecommandationPari _decider(ZtCourse c, {bool actifs = true}) {
  final List<ZtPartant> s = c.partantsParRangIA;
  return deciderPari(
    course: c,
    seuils: _seuils(),
    scoreConf: s.first.scoreIA,
    score2nd: s.length >= 2 ? s[1].scoreIA : null,
    score3: s.length >= 3 ? s[2].scoreIA : null,
    score4: s.length >= 4 ? s[3].scoreIA : null,
    coteTop: s.first.coteDecimale,
    seuilsActifs: actifs,
  );
}

String _pct(double? v) => v == null ? 'null' : '${(v * 100).toStringAsFixed(2)} %';

// ─── Fixtures mesurées (relevées en exécutant ce fichier) ───────────────────

/// Favori NET, SIX partants, cote courte. MESURÉ : P_SG = 47,00 %, P_SP =
/// 66,52 %. La cascade brute conseille « Simple Gagnant » ; D4 le CONSERVE
/// (P_SG ≥ 30 % et cote ≤ 8).
ZtCourse _favoriNetSix() => _course(
      scores: const <double>[88, 70, 62, 55, 48, 42],
      cotes: const <String>['2.5', '9', '12', '15', '20', '25'],
      numCourse: 30,
    );

/// CINQ partants, cote longue. MESURÉ : P_SG = 30,01 %, P_SP = 49,93 %.
/// « Gagnant+Placé » est CONSERVÉ (P_SG ≥ 30 % exigé pour cote > 8).
ZtCourse _gagnantPlaceCinq() => _course(
      scores: const <double>[88, 70, 62, 55, 48],
      cotes: const <String>['9', '12', '15', '20', '25'],
      numCourse: 40,
    );

/// Champ SERRÉ (équilibre) → cascade brute « Couplé Gagnant ». MESURÉ :
/// P_CG = 18,61 % < 35,00 % → D4 ABSTIENT.
ZtCourse _coupleGagnantSousSeuil() => _course(
      scores: const <double>[90, 89, 87, 80, 70, 60],
      cotes: const <String>['2.5', '3.0', '4.0', '9', '12', '15'],
      numCourse: 50,
    );

/// Champ SERRÉ modéré → cascade brute « Couplé Placé ». MESURÉ :
/// P_CP = 37,29 % < 45,00 % → D4 ABSTIENT.
ZtCourse _couplePlaceSousSeuil() => _course(
      scores: const <double>[70, 68, 66, 60, 55, 50],
      cotes: const <String>['2.8', '3.2', '4.2', '9', '12', '15'],
      numCourse: 60,
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    await IaMemoryService.instance.recharger();
  });

  // ═════════════════════════════════════════════════════════════════════════
  //  A — ÉQUIVALENCE PROCESSUS PRINCIPAL / ISOLATE
  // ═════════════════════════════════════════════════════════════════════════
  group('A — équivalence processus principal / isolate', () {
    test('A.1 — sur une décision NON abstentionnelle, l\'isolate rend le même '
        'verdict que le processus principal', () {
      final ZtCourse c = _favoriNetSix();
      final List<ZtPartant> s = c.partantsParRangIA;
      final TableCalibrationDecisionnelle table =
          TableCalibrationDecisionnelle.livree();

      final RecommandationPari principal = deciderPari(
        course: c,
        seuils: _seuils(),
        scoreConf: s.first.scoreIA,
        score2nd: s[1].scoreIA,
        score3: s[2].scoreIA,
        score4: s[3].scoreIA,
        coteTop: s.first.coteDecimale,
        table: table,
      );
      final RecommandationPari isolat = deciderPariEnIsolate(
        course: c,
        seuils: _seuils(),
        scoreConf: s.first.scoreIA,
        score2nd: s[1].scoreIA,
        score3: s[2].scoreIA,
        score4: s[3].scoreIA,
        coteTop: s.first.coteDecimale,
        tableJson: table.versJson(),
        theta: IaMemoryService.instance.thetaV6,
      );

      // ignore: avoid_print
      print('[A.1] principal=${principal.typePari}/${principal.nbNumeros} '
          '· isolate=${isolat.typePari}/${isolat.nbNumeros}');

      // La fixture DOIT produire une vraie décision : une équivalence entre
      // deux abstentions ne prouverait rien du transport.
      expect(principal.typePari, isNot('À surveiller'),
          reason: 'la fixture doit exercer un chemin de décision réel');
      expect(isolat.typePari, principal.typePari,
          reason: 'deux décisions pour une même course au même instant '
              'seraient la régression que le §2 interdit');
      expect(isolat.nbNumeros, principal.nbNumeros);
      expect(isolat.conseil, principal.conseil);
    });

    test('A.2 — la table §8.4 traverse INTÉGRALEMENT la sérialisation', () {
      final TableCalibrationDecisionnelle t =
          TableCalibrationDecisionnelle.livree();
      final TableCalibrationDecisionnelle? relue =
          TableCalibrationDecisionnelle.depuisJsonComplet(t.versJson());

      // ignore: avoid_print
      print('[A.2] origine=${t.origine} → ${relue?.origine} · '
          'β=${relue?.parametres.beta} γ=${relue?.parametres.gamma}');

      expect(relue, isNotNull,
          reason: 'sans reconstitution, l\'isolate déciderait avec la table '
              'LIVRÉE au lieu de la table de l\'instant');
      expect(relue!.origine, t.origine);
      expect(relue.parametres.beta, t.parametres.beta);
      expect(relue.parametres.gamma, t.parametres.gamma);
      expect(relue.parametres.platt.length, t.parametres.platt.length);
      expect(relue.dateRupture, t.dateRupture);
      expect(relue.nbCoursesAjustement, t.nbCoursesAjustement);
    });

    test('A.3 — une table ILLISIBLE n\'est pas reconstituée (aucune valeur de '
        'substitution)', () {
      // ignore: avoid_print
      print('[A.3] {}→${TableCalibrationDecisionnelle.depuisJsonComplet(<String, dynamic>{})} '
          '· origine vide→${TableCalibrationDecisionnelle.depuisJsonComplet(<String, dynamic>{'origine': ''})} '
          '· null→${TableCalibrationDecisionnelle.depuisJsonComplet(null)}');

      expect(TableCalibrationDecisionnelle.depuisJsonComplet(null), isNull);
      expect(
          TableCalibrationDecisionnelle.depuisJsonComplet(<String, dynamic>{}),
          isNull,
          reason: 'un contenu vide ne doit pas produire une table : '
              'l\'appelant retombe sur le mécanisme existant, il n\'invente rien');
      expect(
          TableCalibrationDecisionnelle.depuisJsonComplet(
              <String, dynamic>{'origine': ''}),
          isNull);
    });
  });

  // ═════════════════════════════════════════════════════════════════════════
  //  B — LE MINIMUM DE CINQ PARTANTS : ORIGINE ET EFFET
  // ═════════════════════════════════════════════════════════════════════════
  group('B — le minimum de cinq partants', () {
    test('B.1 — la valeur est la PROFONDEUR du pari le plus exigeant, et le '
        'contrat uniforme est déclaré comme une limite', () {
      // ignore: avoid_print
      print('[B.1] kEffectifMinimalDecisionnel=$kEffectifMinimalDecisionnel '
          '· profondeur Quinté+=${regleNbNumerosPourTypePari('Quinté+')}');

      expect(kEffectifMinimalDecisionnel, 5,
          reason: 'valeur protégée : elle ne doit pas dériver');
      // ORIGINE, et non nécessité : la règle officielle des numéros établit que
      // le Quinté+ retient 5 chevaux. C'est le pari le plus profond couvert.
      expect(regleNbNumerosPourTypePari('Quinté+'), kEffectifMinimalDecisionnel,
          reason: 'le minimum doit rester ÉGAL à la profondeur du pari le plus '
              'exigeant : c\'est ce qui le justifie, et non un chiffre choisi');

      // ── LE CONTRAT, DIT SANS EMBELLISSEMENT ────────────────────────────
      // La garde est UNIFORME : elle s'applique à TOUS les paris, y compris
      // ceux qui n'ont besoin que de 1 à 3 places. Ce n'est PAS démontré
      // nécessaire par type de pari — c'est un CHOIX de contrat, retenu pour
      // qu'une même course produise une famille de probabilités comparable
      // d'un type à l'autre. Le dire ici empêche de le présenter comme une
      // obligation réglementaire qu'il n'est pas.
      expect(regleNbNumerosPourTypePari('Couplé Placé'), lessThan(kEffectifMinimalDecisionnel),
          reason: 'preuve que la garde est PLUS STRICTE que ce qu\'exige un '
              'Couplé Placé : le minimum est donc uniforme, non spécifique');
      expect(regleNbNumerosPourTypePari('Simple Gagnant'),
          lessThan(kEffectifMinimalDecisionnel));
    });

    test('B.2 — à 5 partants D4 STATUE ; à 4 il REFUSE en nommant le motif',
        () {
      final ZtCourse cinq = _course(
        scores: const <double>[90, 78, 66, 55, 45],
        cotes: const <String>['2.0', '9', '12', '15', '20'],
        numCourse: 41,
      );
      final ZtCourse quatre = _course(
        scores: const <double>[90, 78, 66, 55],
        cotes: const <String>['2.0', '9', '12', '15'],
        numCourse: 42,
      );

      final ContexteD4? ctx5 = contexteD4PourCourse(cinq);
      final ContexteD4? ctx4 = contexteD4PourCourse(quatre);

      // ignore: avoid_print
      print('[B.2] n=5 → disponible=${ctx5?.probabilites.disponible} · '
          'n=4 → disponible=${ctx4?.probabilites.disponible} '
          'motif=${ctx4?.probabilites.motifIndisponibilite?.name}');

      expect(ctx5, isNotNull, reason: 'D4 doit PARTICIPER à 5 partants');
      expect(ctx5!.probabilites.disponible, isTrue,
          reason: 'à l\'effectif minimal, la distribution doit être CALCULÉE '
              '— sinon D4 ne déciderait jamais');

      expect(ctx4, isNotNull,
          reason: 'un contexte indisponible n\'est pas un silence : il PORTE '
              'son motif');
      expect(ctx4!.probabilites.disponible, isFalse);
      expect(ctx4.probabilites.motifIndisponibilite,
          MotifIndisponibiliteDecision.effectifInsuffisant,
          reason: 'le refus doit être NOMMÉ, jamais confondu avec une autre '
              'cause d\'indisponibilité');

      // Effet observable sur la décision : à 4 partants, D4 ne statue pas, donc
      // la décision historique est CONSERVÉE — c'est le contrat.
      final RecommandationPari r4 = _decider(quatre);
      final RecommandationPari r4off = _decider(quatre, actifs: false);
      // ignore: avoid_print
      print('[B.2] n=4 décision avec D4=${r4.typePari} · sans D4=${r4off.typePari}');
      expect(r4.typePari, r4off.typePari,
          reason: 'sous l\'effectif minimal, D4 n\'arbitre pas : il ne doit '
              'donc RIEN changer à la décision historique');
    });
  });

  // ═════════════════════════════════════════════════════════════════════════
  //  C — PROVENANCE DE LA DÉCISION
  // ═════════════════════════════════════════════════════════════════════════
  group('C — provenance de la décision', () {
    test('C.1 — sans fiche T0, la décision est dite « instantSansFiche » et '
        'n\'est jamais présentée comme un T0', () {
      final ZtCourse c = _course(
        scores: const <double>[88, 70, 62, 55, 48, 42],
        cotes: const <String>['2.5', '9', '12', '15', '20', '25'],
        numCourse: 31,
      );
      final DecisionCourse d = deciderOuLire(course: c);

      // ignore: avoid_print
      print('[C.1] origine=${d.origine.name} type=${d.recommandation.typePari} '
          'pronostic=${d.pronostic}');

      expect(d.origine, OrigineDecision.instantSansFiche,
          reason: 'aucune fiche n\'existe : le DIRE est la seule façon de ne '
              'pas présenter une décision d\'instant comme une décision T0');
      expect(d.estLueT0, isFalse);
      expect(d.pronostic, isNull,
          reason: 'aucune fiche ne doit être FABRIQUÉE pour justifier la '
              'décision');
      // Et surtout : la décision d'instant n'est pas ÉCRITE comme un T0.
      expect(IaMemoryService.instance.getPronostic(cleCoursePourDecision(c)!),
          isNull,
          reason: 'une décision d\'instant ne doit JAMAIS être enregistrée '
              'comme une authentique décision T0 passée');
    });

    test('C.2 — la clé de course suit le format EXACT de la persistance', () {
      final ZtCourse c = _favoriNetSix();
      // ★ BLOC 3 / LOT 2 — MANDAT CORRECTIF (§3, 4ᵉ passe) : la clé peut être
      //   `null` — quand le jour du programme n'est pas établi, aucune date
      //   n'est inventée. L'assertion de format est CONSERVÉE telle quelle,
      //   et complétée : la date portée est celle du PROGRAMME.
      final String? cle = cleCoursePourDecision(c);
      expect(cle, isNotNull,
          reason: 'la fixture porte un `dateStr` valide : la clé existe');
      final String cleNonNulle = cle!;
      final DateTime dep = c.heureDateTime;
      final String dj = dep.day.toString().padLeft(2, '0');
      final String dm = dep.month.toString().padLeft(2, '0');

      // ignore: avoid_print
      print('[C.2] clé=$cleNonNulle · anchor=${c.anchor} · départ=' 
          '${dep.toIso8601String()} · programme=${c.jourProgrammeJjmmaaaa}');

      expect(RegExp(r'^R\d+C\d+_\d{8}$').hasMatch(cleNonNulle), isTrue,
          reason: 'clé mesurée : $cleNonNulle');
      expect(cleNonNulle.endsWith('$dj$dm${dep.year}'), isTrue,
          reason: 'ici programme et départ coïncident (15:15) — la clé doit '
              'rester celle de la persistance');
      expect(cleNonNulle.endsWith(c.jourProgrammeJjmmaaaa!), isTrue,
          reason: '★ §3 : la clé encode le JOUR DU PROGRAMME');
    });

    test('C.2b — hors minuit, la clé suit le PROGRAMME et non le départ', () {
      //  Course du programme du 27/12 partant le 28/12 à 00h15 : l'instant de
      //  départ porte le 28, l'identité officielle le 27.
      final ZtCourse c = _favoriNetSix().copyWith(
        dateStr: '27122026',
        heure: '00:15',
      );
      final String? cle = cleCoursePourDecision(c);
      expect(cle, isNotNull);
      // ignore: avoid_print
      print('[C.2b] clé=$cle · départ=${c.heureDateTime.toIso8601String()}');
      expect(cle!.endsWith('27122026'), isTrue,
          reason: 'l\'identité est le jour du PROGRAMME');
      expect(cle.endsWith('28122026'), isFalse,
          reason: 'le jour civil du départ n\'est jamais une identité');
    });

    test('C.2c — sans jour de programme, aucune clé n\'est fabriquée', () {
      final ZtCourse c = _favoriNetSix().copyWith(dateStr: '');
      // ignore: avoid_print
      print('[C.2c] clé=${cleCoursePourDecision(c)}');
      expect(cleCoursePourDecision(c), isNull,
          reason: 'aucune preuve d\'identité ⇒ aucune date inventée');
    });

    test('C.3 — une fiche existante est LUE, et sa provenance est publiée',
        () async {
      final ZtCourse c = _favoriNetSix();
      final String cle = cleCoursePourDecision(c)!;
      // Type VOLONTAIREMENT différent de ce que la cascade produirait : si la
      // lecture n'avait pas lieu, l'assertion verrait la valeur calculée.
      await IaMemoryService.instance.enregistrerPronostic(
        courseKey: cle,
        course: c,
        partantsClasses: c.partantsParRangIA,
        typePariConseille: 'Tiercé',
      );

      final DecisionCourse d = deciderOuLire(course: c);

      // ignore: avoid_print
      print('[C.3] fiche=$cle → origine=${d.origine.name} '
          'type=${d.recommandation.typePari} nb=${d.recommandation.nbNumeros}');

      expect(d.origine, OrigineDecision.persisteeT0,
          reason: 'une fiche existe : la décision doit être LUE, pas refaite');
      expect(d.recommandation.typePari, 'Tiercé',
          reason: 'c\'est la valeur PERSISTÉE qui sort, même si la cascade '
              'produirait autre chose aujourd\'hui');
      expect(d.recommandation.nbNumeros, 3,
          reason: 'le nombre de numéros vient de la règle OFFICIELLE appliquée '
              'au type LU, pas d\'une valeur locale');
      expect(d.pronostic?.courseKey, cle);
      expect(d.pronostic?.typePariConseille, 'Tiercé');
    });
  });

  // ═════════════════════════════════════════════════════════════════════════
  //  D — AUCUN RECALCUL HISTORIQUE
  // ═════════════════════════════════════════════════════════════════════════
  group('D — aucun recalcul historique', () {
    test('D.1 — une décision persistée survit à un changement COMPLET de '
        'contexte (table, θ, activation D4)', () async {
      final ZtCourse c = _favoriNetSix();
      final String cle = cleCoursePourDecision(c)!;
      await IaMemoryService.instance.enregistrerPronostic(
        courseKey: cle,
        course: c,
        partantsClasses: c.partantsParRangIA,
        typePariConseille: 'Tiercé',
      );

      // ① Contexte A : table livrée, θ explicite NON NUL, D4 actif.
      final DecisionCourse a = deciderOuLire(
        course: c,
        table: TableCalibrationDecisionnelle.livree(),
        theta: const <double>[9, 9, 9],
        seuilsActifs: true,
      );
      // ② Contexte B : aucune table (donc table LIVRÉE par défaut), θ absent,
      //    D4 DÉSACTIVÉ. Rien n'est commun aux deux appels hors la fiche.
      final DecisionCourse b = deciderOuLire(
        course: c,
        table: null,
        theta: null,
        seuilsActifs: false,
      );

      // ignore: avoid_print
      print('[D.1] contexteA=${a.recommandation.typePari}/${a.origine.name} · '
          'contexteB=${b.recommandation.typePari}/${b.origine.name}');

      expect(b.recommandation.typePari, a.recommandation.typePari,
          reason: 'recalculer une décision historique avec les paramètres '
              'ACTUELS produirait une décision qui n\'a jamais eu lieu');
      expect(a.recommandation.typePari, 'Tiercé');
      expect(b.recommandation.typePari, 'Tiercé');
      expect(b.origine, OrigineDecision.persisteeT0);
      expect(b.recommandation.nbNumeros, a.recommandation.nbNumeros);
    });
  });

  // ═════════════════════════════════════════════════════════════════════════
  //  E — D4 ACTIF / DÉSACTIVÉ : RECOMMANDATIONS ET ABSTENTIONS
  // ═════════════════════════════════════════════════════════════════════════
  group('E — état d\'activation de D4', () {
    test('E.1 — l\'activation de PRODUCTION est mesurée et vaut `true`', () {
      // ignore: avoid_print
      print('[E.1] kSeuilsD4Actifs=$kSeuilsD4Actifs (PRODUCTION)');

      expect(kSeuilsD4Actifs, isTrue,
          reason: 'c\'est cet état, et non un drapeau de test, qui fait que D4 '
              'décide réellement dans l\'application');
      expect(contexteD4PourCourse(_favoriNetSix()), isNotNull,
          reason: 'en production, le contexte est effectivement produit');
    });

    test('E.2 — D4 DÉSACTIVÉ retrouve EXACTEMENT le comportement historique',
        () {
      for (final ZtCourse c in <ZtCourse>[
        _favoriNetSix(),
        _gagnantPlaceCinq(),
        _coupleGagnantSousSeuil(),
        _couplePlaceSousSeuil(),
      ]) {
        final List<ZtPartant> s = c.partantsParRangIA;
        // Chemin historique : la cascade NUE, sans contexte D4.
        final RecommandationPari historique = cascadeRecommandation(
          course: c,
          seuils: _seuils(),
          scoreConf: s.first.scoreIA,
          score2nd: s.length >= 2 ? s[1].scoreIA : null,
          score3: s.length >= 3 ? s[2].scoreIA : null,
          score4: s.length >= 4 ? s[3].scoreIA : null,
          coteTop: s.first.coteDecimale,
        );
        final RecommandationPari desactive = _decider(c, actifs: false);

        // ignore: avoid_print
        print('[E.2] R1C${c.numCourse} : '
            'historique=${historique.typePari}/${historique.nbNumeros} · '
            'désactivé=${desactive.typePari}/${desactive.nbNumeros}');

        expect(desactive.typePari, historique.typePari,
            reason: 'la désactivation doit rendre le comportement historique '
                'au caractère près — sinon ce n\'est pas un interrupteur franc');
        expect(desactive.nbNumeros, historique.nbNumeros);
        expect(desactive.conseil, historique.conseil);
      }
    });

    test('E.3 — D4 ACTIF CONSERVE un pari admissible (favori net, P_SG 47,00 %)',
        () {
      final ZtCourse c = _favoriNetSix();
      final ContexteD4 ctx = contexteD4PourCourse(c)!;
      final RecommandationPari brut = _decider(c, actifs: false);
      final RecommandationPari avecD4 = _decider(c);

      // ignore: avoid_print
      print('[E.3] brut=${brut.typePari} → D4=${avecD4.typePari} · '
          'P_SG=${_pct(ctx.probabilites.probabiliteSimpleGagnant)} '
          'cote=${c.partantsParRangIA.first.coteDecimale}');

      expect(ctx.probabilites.disponible, isTrue);
      // MESURÉ : P_SG = 47,00 % ≥ 30 % et cote 2,5 ≤ 8,0 → CONFIRMÉ.
      expect(ctx.probabilites.probabiliteSimpleGagnant,
          greaterThanOrEqualTo(kD4SimpleGagnantProba));
      expect(c.partantsParRangIA.first.coteDecimale,
          lessThanOrEqualTo(kD4CoteSimpleGagnantMax));
      expect(brut.typePari, 'Simple Gagnant');
      expect(avecD4.typePari, 'Simple Gagnant',
          reason: 'D4 CONFIRME, il ne substitue jamais un autre pari');
      expect(avecD4.nbNumeros, brut.nbNumeros);
    });

    test('E.4 — D4 ACTIF CONSERVE « Gagnant+Placé » à cinq partants '
        '(P_SG 30,01 % ≥ 30 % pour cote > 8)', () {
      final ZtCourse c = _gagnantPlaceCinq();
      final ContexteD4 ctx = contexteD4PourCourse(c)!;
      final RecommandationPari avecD4 = _decider(c);

      // ignore: avoid_print
      print('[E.4] D4=${avecD4.typePari} · '
          'P_SG=${_pct(ctx.probabilites.probabiliteSimpleGagnant)} · '
          'P_SP=${_pct(ctx.probabilites.probabiliteSimplePlace)} · '
          'cote=${c.partantsParRangIA.first.coteDecimale}');

      expect(ctx.probabilites.disponible, isTrue);
      expect(c.partantsParRangIA.first.coteDecimale,
          greaterThan(kD4CoteSimpleGagnantMax),
          reason: 'la branche Gagnant+Placé n\'existe que pour cote longue');
      expect(ctx.probabilites.probabiliteSimpleGagnant,
          greaterThanOrEqualTo(kD4GagnantPlaceProbaGagnant));
      expect(avecD4.typePari, 'Gagnant+Placé',
          reason: 'le seuil de 30 % est satisfait : D4 conserve le pari');
      // MESURÉ : `_gagnantPlace` porte `nbNumeros: 1` — le pari sécurise la
      // mise sur UN cheval (gagnant ET placé sur le même numéro). Ce n'est pas
      // un Couplé : l'attente correcte est 1, et elle est vérifiée, pas
      // contournée.
      expect(avecD4.nbNumeros, 1,
          reason: 'Gagnant+Placé = un seul numéro, deux mises');
    });

    test('E.5 — D4 ACTIF ABSTIENT un Couplé Gagnant sous son seuil, et NOMME '
        'le seuil', () {
      final ZtCourse c = _coupleGagnantSousSeuil();
      final ContexteD4 ctx = contexteD4PourCourse(c)!;
      final RecommandationPari brut = _decider(c, actifs: false);
      final RecommandationPari avecD4 = _decider(c);

      // ignore: avoid_print
      print('[E.5] brut=${brut.typePari} → D4=${avecD4.typePari} · '
          'P_CG=${_pct(ctx.probabilites.probabiliteCoupleGagnant)} '
          '(seuil ${_pct(kD4CoupleGagnantProba)}) · conseil="${avecD4.conseil}"');

      expect(brut.typePari, 'Couplé Gagnant',
          reason: 'la cascade brute doit bien proposer ce pari, sinon '
              'l\'abstention ne prouverait rien');
      expect(ctx.probabilites.probabiliteCoupleGagnant,
          lessThan(kD4CoupleGagnantProba),
          reason: 'P_CG mesuré 18,61 % < 35,00 %');
      expect(avecD4.typePari, 'À surveiller');
      expect(avecD4.nbNumeros, 0,
          reason: 'une abstention ne propose aucun numéro');
      expect(avecD4.conseil, contains('D4'),
          reason: 'le motif doit NOMMER D4 : une abstention muette serait '
              'indistinguable d\'une panne');
      expect(avecD4.conseil, contains('P_CG'));
      expect(avecD4.conseil, contains('35.0'));
    });

    test('E.6 — D4 ACTIF ABSTIENT un Couplé Placé sous son seuil', () {
      final ZtCourse c = _couplePlaceSousSeuil();
      final ContexteD4 ctx = contexteD4PourCourse(c)!;
      final RecommandationPari brut = _decider(c, actifs: false);
      final RecommandationPari avecD4 = _decider(c);

      // ignore: avoid_print
      print('[E.6] brut=${brut.typePari} → D4=${avecD4.typePari} · '
          'P_CP=${_pct(ctx.probabilites.probabiliteCouplePlace)} '
          '(seuil ${_pct(kD4CouplePlaceProba)}) · conseil="${avecD4.conseil}"');

      expect(brut.typePari, 'Couplé Placé');
      expect(ctx.probabilites.probabiliteCouplePlace,
          lessThan(kD4CouplePlaceProba),
          reason: 'P_CP mesuré 37,29 % < 45,00 %');
      expect(avecD4.typePari, 'À surveiller');
      expect(avecD4.conseil, contains('P_CP'));
      expect(avecD4.conseil, contains('45.0'));
    });

    test('E.7 — le Quarté est INERTE : aucune probabilité ne lui est imposée',
        () {
      // ignore: avoid_print
      print('[E.7] kD4QuarteProba=$kD4QuarteProba');

      expect(kD4QuarteProba, isNull,
          reason: 'le Quarté n\'a pas de seuil de probabilité : D4 ne doit ni '
              'le confirmer ni l\'abstenir sur un seuil inexistant');
    });
  });

  // ═════════════════════════════════════════════════════════════════════════
  //  F — L'ÉLIGIBILITÉ N'EST PAS CONTOURNÉE
  // ═════════════════════════════════════════════════════════════════════════
  group('F — l\'éligibilité n\'est pas contournée', () {
    test('F.1 — une offre publiée et VIDE produit une abstention DITE', () {
      final ZtCourse c = _favoriNetSix().copyWith(offreParisPmu: const <String>[]);
      final RecommandationPari reco = _decider(c, actifs: false);

      // ignore: avoid_print
      print('[F.1] offre vide → type=${reco.typePari} '
          'elig=${reco.eligibilite?.name} conseil="${reco.conseil}"');

      expect(reco.eligibilite, EligibilitePari.aucunPariDisponible,
          reason: 'une offre publiée et vide doit être DITE, pas ignorée');
      expect(reco.typePari, 'À surveiller');
      expect(reco.nbNumeros, 0);
    });

    test('F.2 — un type ABSENT de l\'offre est FERMÉ, et D4 ne peut pas '
        'l\'ouvrir', () {
      final ZtCourse c =
          _favoriNetSix().copyWith(offreParisPmu: const <String>['SIMPLE_PLACE']);

      // ① Le contrôle d'éligibilité lui-même, mesuré directement.
      expect(eligibilitePariConseille(c, 'Simple Gagnant'), EligibilitePari.ferme,
          reason: 'SIMPLE_GAGNANT n\'est pas dans l\'offre publiée');

      // ② Et la décision EFFECTIVE ne propose jamais un pari hors offre, que
      //    D4 ait statué ou non.
      final RecommandationPari avecD4 = _decider(c);
      final RecommandationPari sansD4 = _decider(c, actifs: false);

      // ignore: avoid_print
      print('[F.2] offre=[SIMPLE_PLACE] · D4=${avecD4.typePari}/'
          '${avecD4.eligibilite?.name} · sansD4=${sansD4.typePari}/'
          '${sansD4.eligibilite?.name}');

      for (final RecommandationPari r in <RecommandationPari>[avecD4, sansD4]) {
        expect(r.typePari, anyOf('À surveiller', 'Simple Placé'),
            reason: 'aucun pari hors offre ne doit sortir : l\'arbitrage D4 '
                'est ANTÉRIEUR au contrôle d\'éligibilité et ne peut donc pas '
                'le contourner');
        if (r.typePari != 'À surveiller') {
          expect(r.eligibilite, isNotNull,
              reason: 'une recommandation non abstentionnelle doit avoir été '
                  'confrontée à l\'offre réelle');
        }
      }
    });

    test('F.3 — une abstention D4 ne porte pas de verdict d\'éligibilité', () {
      final ZtCourse c = _coupleGagnantSousSeuil();
      final RecommandationPari reco = _decider(c);

      // ignore: avoid_print
      print('[F.3] abstention=${reco.typePari} elig=${reco.eligibilite?.name}');

      expect(reco.typePari, 'À surveiller');
      expect(reco.eligibilite, isNull,
          reason: 'une abstention ne propose aucun pari : il n\'y a rien à '
              'confronter à l\'offre, et affirmer une ouverture sur un pari '
              'non proposé serait une promesse fausse');
    });
  });
}
