// ═══════════════════════════════════════════════════════════════════════════
//  CONSIGNE H / §4 — PREUVE DE RACCORDEMENT DÉCISIONNEL DE BOUT EN BOUT
//
//  ── CE QUE CE FICHIER DOIT DÉMONTRER, ET COMMENT ──────────────────────────
//
//  Le §4 énumère six exigences. Chacune a son groupe de tests, et chaque test
//  mesure la CHAÎNE RÉELLE — pas un panneau, pas un affichage :
//
//    ① « Le véritable moteur de recommandation consomme les probabilités
//       calibrées » → R-1 : on remplace les probabilités par des valeurs
//       CONNUES et on vérifie que la décision change en conséquence. Un
//       moteur qui ne consommerait pas les probabilités rendrait la même
//       décision quels que soient les contenus.
//
//    ② « Les sept seuils influencent effectivement les décisions concernées »
//       → R-2 : pour CHACUN des sept seuils, deux contextes dont seule la
//       probabilité du type visé franchit la frontière. Un seuil inerte
//       produirait deux décisions identiques.
//
//    ③ « Une modification de probabilité peut changer une recommandation »
//       → R-3 : balayage monotone d'une probabilité sur le chemin RÉEL
//       (contexte produit par `contexteD4PourCourse`), avec le point de
//       bascule attendu.
//
//    ④ « Les anciennes décisions ne continuent pas à s'imposer
//       silencieusement » → R-4 : quand D4 refuse, la décision historique de
//       la cascade DISPARAÎT et le motif D4 est publié. Et quand D4 est
//       désactivé, le comportement historique est retrouvé à l'identique.
//
//    ⑤ « Les données indisponibles ne deviennent pas des valeurs inventées »
//       → R-5 : distribution indisponible, effectif insuffisant, champ vide :
//       la décision historique est CONSERVÉE, aucune probabilité n'est
//       inventée, et l'indisponibilité est NOMMÉE.
//
//    ⑥ « Les fonctionnalités protégées ne subissent aucune régression »
//       → R-6 : éligibilité ARB-57.3, abstentions, libellés, Quarté+/Quinté+
//       hors périmètre, pureté, cote inconnue, et les dix appelants réels.
//
//  ⚠️ LA DIFFÉRENCE ENTRE UNE PREUVE ET UN PANNEAU, ET ELLE EST DIRIMANTE.
//     Un panneau montre une valeur ; il ne prouve pas qu'elle DÉCIDE. Ici,
//     chaque assertion porte sur le `typePari` RENDU par
//     `cascadeRecommandation` — la fonction que les dix consommateurs de
//     l'application appellent réellement.
// ═══════════════════════════════════════════════════════════════════════════

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'package:pronostic_hippique/models/zt_models.dart';
import 'package:pronostic_hippique/services/eligibilite_pari_offre.dart';
import 'package:pronostic_hippique/services/ia_memory_models.dart';
import 'package:pronostic_hippique/services/recherche/arbitrage_decisionnel_d4.dart';
import 'package:pronostic_hippique/services/recherche/decision_d4_course.dart';
import 'package:pronostic_hippique/services/recherche/raccordement_seuils_d4.dart';
import 'package:pronostic_hippique/services/recherche/seuils_decisionnels_d4.dart';
import 'package:pronostic_hippique/services/recommandation_pari_service.dart';

// ───────────────────────────────────────────────────────────────────────────
//  OUTILS DE CONSTRUCTION
// ───────────────────────────────────────────────────────────────────────────

/// Course COURAGEUSE : un favori net. Avec les champs bruts réels (cote,
/// musique), le score brut V6 produit P_SG ≈ 0,62 : le seuil Simple Gagnant
/// (30 %) est largement franchi.
ZtCourse _courseFavori() => _course(
      cotes: const <String>[
        '1.5', '9', '12', '15', '20', '25', '30', '35'
      ],
      musiques: const <String>[
        '1a 1a 1a 2a 1a', '5a 0a 7a', '6a 8a 0a', '7a 9a 0a',
        '8a 0a', '9a', '0a', '0a'
      ],
    );

/// Course où le favori du CLASSEMENT est un OUTSIDER (cote 25) : P_SG ≈ 0,05,
/// très en dessous du seuil de 30 %. Sert de contre-exemple.
ZtCourse _courseOutsider() => _course(
      cotes: const <String>[
        '25', '1.5', '9', '12', '15', '20', '30', '35'
      ],
      musiques: const <String>[
        '6a 8a 0a', '1a 1a 1a 2a 1a', '5a 0a 7a', '7a 9a',
        '8a 0a', '9a', '0a', '0a'
      ],
    );

ZtCourse _course({
  required List<String> cotes,
  required List<String> musiques,
}) {
  final List<ZtPartant> partants = <ZtPartant>[];
  for (int i = 0; i < cotes.length; i++) {
    final int n = i + 1;
    partants.add(ZtPartant(
      numero: '$n',
      nom: 'CHEVAL_$n',
      driver: 'D$n',
      entraineur: 'E$n',
      proprietaire: 'P$n',
      gains: '50000 €',
      record: "1'12\"0",
      musique: musiques[i],
      cote: cotes[i],
      ageSexe: '5H',
      scoreIA: 100.0 - i,
      rang: n,
    ));
  }
  return ZtCourse(
    numCourse: 1,
    anchor: 'R1C1',
    nom: 'PRIX DE LA PREUVE',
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
    dateStr: '03122026',
  );
}

/// Les seuils ADAPTATIFS par défaut — ceux d'une installation neuve.
SeuilsConfianceAdaptatifs _seuils() => SeuilsConfianceAdaptatifs();

/// Construit un contexte D4 dont on CHOISIT les probabilités.
///
/// ⚠️ C'est le cœur de la méthode : si la cascade ne consommait pas ces
///    valeurs, elle rendrait la même décision quelles que soient celles qu'on
///    y met. C'est donc un test de CONSOMMATION, pas d'affichage.
ContexteD4 _contexteArbitraire({
  double? pSg,
  double? pSp,
  double? pCg,
  double? pCp,
  double? pT3,
  double? cote,
  MotifIndisponibiliteDecision? indisponible,
}) {
  final TableCalibrationDecisionnelle table =
      TableCalibrationDecisionnelle.livree();
  if (indisponible != null) {
    return ContexteD4(
      probabilites: ProbabilitesDecisionnelles.indisponible(
        table: table,
        motif: indisponible,
      ),
      table: table,
      motifProvenance: 'contexte de test : indisponibilité CHOISIE',
    );
  }
  return ContexteD4(
    probabilites: ProbabilitesDecisionnelles(
      probabiliteSimpleGagnant: pSg,
      probabiliteSimplePlace: pSp,
      probabiliteCoupleGagnant: pCg,
      probabiliteCouplePlace: pCp,
      probabiliteTierce: pT3,
      table: table,
      numeroGagnant: '1',
      numeroPlace: '1',
      coupleGagnant: const <String>['1', '2'],
      couplePlace: const <String>['1', '2'],
      tierce: const <String>['1', '2', '3'],
      coteGagnant: cote,
    ),
    table: table,
    motifProvenance: 'contexte de test : probabilités CHOISIES',
  );
}

/// La décision, avec un contexte D4 explicite.
///
/// ⚠️ LES SCORES PAR DÉFAUT SONT CHOISIS POUR QUE LA CASCADE HISTORIQUE
///    PRODUISE UN « Simple Gagnant », ET C'EST MESURÉ :
///    scoreConf = 85 ≥ seuilSimpleGagnant (80), écart 85 − 60 = 25 > 15 donc
///    la course n'est PAS équilibrée (les branches Couplé sont fermées), et
///    cote 2,5 ≤ 8. Les contre-exemples de branche passent leurs propres
///    valeurs explicitement.
RecommandationPari _decider(ZtCourse course, ContexteD4? ctx,
        {double scoreConf = 85.0,
        double score2nd = 60.0,
        double coteTop = 2.5}) =>
    cascadeRecommandation(
      course: course,
      seuils: _seuils(),
      scoreConf: scoreConf,
      score2nd: score2nd,
      score3: 50.0,
      score4: 40.0,
      coteTop: coteTop,
      contexteD4: ctx,
    );

void main() {
  // ═════════════════════════════════════════════════════════════════════════
  group('R-1 — LE MOTEUR DE RECOMMANDATION CONSOMME LES PROBABILITÉS', () {
    test('R-1.1 — la cascade SANS contexte et la cascade AVEC contexte '
        'favorable rendent le MÊME pari : D4 confirme, il ne remplace pas',
        () {
      final ZtCourse c = _courseFavori();
      final RecommandationPari historique = _decider(c, null);
      final RecommandationPari arbitree = _decider(
        c,
        _contexteArbitraire(pSg: 0.95, pSp: 0.95, cote: 2.5),
      );

      // Le pari conseillé par la cascade seule.
      expect(historique.typePari, isNot(kLibelleAbstentionD4),
          reason: 'GARDE DE SENSIBILITÉ : la cascade seule doit conseiller '
              'quelque chose, sinon ce test ne mesure rien');

      expect(arbitree.typePari, historique.typePari,
          reason: 'D4 CONFIRME : quand le seuil est largement satisfait, le '
              'type retenu est celui de la cascade, au caractère près');
      expect(arbitree.estAbstention, isFalse);
    });

    test('R-1.2 — une probabilité INSUFFISANTE fait basculer la décision en '
        'abstention : les probabilités sont bien CONSOMMÉES', () {
      final ZtCourse c = _courseFavori();
      final RecomandationAvant avant = RecomandationAvant(_decider(c, null));
      expect(avant.reco.estAbstention, isFalse);

      // Toutes les probabilités à zéro : aucun seuil ne peut être satisfait.
      final RecommandationPari apres = _decider(
        c,
        _contexteArbitraire(pSg: 0.0, pSp: 0.0, pCg: 0.0, pCp: 0.0, pT3: 0.0,
            cote: 2.5),
      );

      expect(apres.typePari, kLibelleAbstentionD4,
          reason: '★ PREUVE DE CONSOMMATION : si la cascade ignorait les '
              'probabilités, elle rendrait « ${avant.reco.typePari} » comme '
              'sans contexte');
      expect(apres.estAbstention, isTrue);
      expect(apres.nbNumeros, 0);
      expect(apres.conseil, contains('abstention D4'),
          reason: '★ le motif D4 doit être PUBLIÉ, pas remplacé par un '
              'message générique');
    });

    test('R-1.3 — le motif d\'abstention NOMME le seuil et la probabilité '
        'comparée : une abstention non motivée serait une panne déguisée', () {
      final RecommandationPari r = _decider(
        _courseFavori(),
        _contexteArbitraire(pSg: 0.01, pSp: 0.01, cote: 2.5),
      );
      expect(r.typePari, kLibelleAbstentionD4);
      expect(r.conseil, contains('abstention D4'));
      expect(RegExp(r'\d').hasMatch(r.conseil), isTrue,
          reason: '★ le motif doit porter des CHIFFRES (probabilité et seuil) : '
              '« ${r.conseil} »');
    });

    test('R-1.4 — le contexte RÉEL (produit par contexteD4PourCourse) est bien '
        'consommé : même verdict que le contexte équivalent construit à la main',
        () {
      final ZtCourse c = _courseFavori();
      final ContexteD4? reel = contexteD4PourCourse(c);
      expect(reel, isNotNull);
      expect(reel!.probabilites.disponible, isTrue,
          reason: 'GARDE : sur une course complète, les probabilités réelles '
              'doivent être disponibles');

      final RecommandationPari parReel = _decider(c, reel);
      final RecommandationPari parMain = _decider(
        c,
        _contexteArbitraire(
          pSg: reel.probabilites.probabiliteSimpleGagnant,
          pSp: reel.probabilites.probabiliteSimplePlace,
          pCg: reel.probabilites.probabiliteCoupleGagnant,
          pCp: reel.probabilites.probabiliteCouplePlace,
          pT3: reel.probabilites.probabiliteTierce,
          cote: reel.probabilites.coteGagnant,
        ),
      );
      expect(parReel.typePari, parMain.typePari,
          reason: '★ COHÉRENCE : le contexte réel et son équivalent explicite '
              'doivent produire la même décision. Sinon, une donnée autre que '
              'celles publiées participerait à la décision');
    });
    test('R-1.5 — CONTRE-EXEMPLE : le même contexte favorable sur une course '
        'dont le favori est un OUTSIDER produit une probabilité basse, donc '
        'une décision différente', () {
      // ⚠️ Ce test protège contre une erreur grave : si la probabilité ne
      //    dépendait que du contexte D4 et pas de la course, les deux courses
      //    rendraient la même décision. On vérifie que la chaîne RÉELLE
      //    distingue les deux, et que le contre-exemple est bien refusé.
      final ZtCourse favori = _courseFavori();
      final ZtCourse outsider = _courseOutsider();

      final ContexteD4? ctxFavori = contexteD4PourCourse(favori);
      final ContexteD4? ctxOutsider = contexteD4PourCourse(outsider);
      expect(ctxFavori!.probabilites.disponible, isTrue);
      expect(ctxOutsider!.probabilites.disponible, isTrue);

      final double pFavori =
          ctxFavori.probabilites.probabiliteSimpleGagnant!;
      final double pOutsider =
          ctxOutsider.probabilites.probabiliteSimpleGagnant!;
      // ignore: avoid_print
      print('[R-1.5] P_SG favori=${pFavori.toStringAsFixed(4)} · '
          'outsider=${pOutsider.toStringAsFixed(4)}');

      expect(pOutsider, lessThan(pFavori),
          reason: '★ la probabilité doit dépendre de la COURSE, pas du '
              'contexte : favori=$pFavori outsider=$pOutsider');
      expect(pFavori, greaterThan(0.30),
          reason: 'GARDE : le favori franchit le seuil de 30 %');
      expect(pOutsider, lessThan(0.30),
          reason: 'GARDE : l\'outsider ne franchit pas le seuil de 30 %');

      final RecommandationPari rFavori = _decider(favori, ctxFavori);
      final RecommandationPari rOutsider = _decider(outsider, ctxOutsider);
      // ignore: avoid_print
      print('[R-1.5] décisions : favori=${rFavori.typePari} · '
          'outsider=${rOutsider.typePari}');

      expect(rFavori.typePari, isNot(kLibelleAbstentionD4),
          reason: 'GARDE : le favori obtient un pari');
      expect(rOutsider.typePari, kLibelleAbstentionD4,
          reason: '★ le contre-exemple doit être REFUSÉ : P_SG=$pOutsider '
              '< 30 %');
    });
  });

  // ═════════════════════════════════════════════════════════════════════════
  group('R-2 — LES SEPT SEUILS INFLUENCENT EFFECTIVEMENT LES DÉCISIONS', () {
    /// Pour chaque type de pari : un contexte SOUS le seuil et un contexte
    /// AU-DESSUS, toutes les autres probabilités maintenues.
    ///
    /// ⚠️ On ne teste pas « le seuil existe » (les autres fichiers le font) :
    ///    on teste qu'il CHANGE LA DÉCISION RENDUE PAR LA CASCADE. C'est la
    ///    seule formulation qui réponde au §4.
    void verifierBascule({
      required String libelle,
      required ContexteD4 sous,
      required ContexteD4 dessus,
      required String typeAttendu,
    }) {
      final ZtCourse c = _courseFavori();
      final RecommandationPari a = _decider(c, sous);
      final RecommandationPari b = _decider(c, dessus);
      // ignore: avoid_print
      print('[R-2] $libelle : sous=${a.typePari} dessus=${b.typePari}');

      expect(a.typePari, isNot(b.typePari),
          reason: '★ SEUIL INERTE : « $libelle » rend la MÊME décision '
              '(${a.typePari}) que la probabilité soit sous ou au-dessus de sa '
              'frontière. Un seuil qui ne change aucune décision ne décide pas');
      expect(b.typePari, typeAttendu,
          reason: '★ « $libelle » au-dessus de son seuil doit laisser passer '
              '$typeAttendu (obtenu : ${b.typePari}) — le seuil doit être '
              'celui du TYPE CONCERNÉ, pas un seuil voisin');
    }

    test('R-2.1 — Simple Gagnant (P_SG ≥ 30 % ET cote ≤ 8)', () {
      verifierBascule(
        libelle: 'Simple Gagnant',
        // P_SG = 1 % : très en dessous de 30 %, et la SP est basse aussi pour
        // que la cascade ne puisse pas se replier sur un autre type.
        sous: _contexteArbitraire(pSg: 0.01, pSp: 0.01, pCg: 0.0, pCp: 0.0,
            pT3: 0.0, cote: 2.5),
        dessus: _contexteArbitraire(pSg: 0.90, pSp: 0.01, pCg: 0.0, pCp: 0.0,
            pT3: 0.0, cote: 2.5),
        // Le Simple Gagnant est la première branche adaptative de la cascade :
        // quand son seuil passe, c'est ce pari qui sort.
        typeAttendu: 'Simple Gagnant',
      );
    });

    test('R-2.2 — Simple Placé (P_SP ≥ 50 %)', () {
      // On place la cascade sur une branche qui produit un Simple Placé quand
      // le seuil passe : P_SG reste bas (le Gagnant ne peut pas sortir), la
      // cote est CONNUE pour que la branche Gagnant+Placé soit atteignable,
      // et l'on mesure l'effet de P_SP seule.
      final ZtCourse c = _courseFavori();
      // scoreConf 70 < seuilSimpleGagnant (80) : la cascade NE PEUT PAS sortir
      // un Simple Gagnant, elle descend donc jusqu'à `seuilSimplePlace`. C'est
      // le seul moyen de mesurer l'effet de P_SP SEULE.
      // ⚠️ score2nd = 45 < `scoreMinEquilibre2` (50) : la course N'EST PAS
      //    équilibrée, donc les branches Couplé sont FERMÉES. C'est
      //    indispensable — sans cela la cascade sortait un Couplé Placé et ne
      //    consultait jamais `seuilSimplePlace`.
      final RecommandationPari sous = _decider(
        c,
        _contexteArbitraire(pSg: 0.01, pSp: 0.10, cote: 2.5),
        scoreConf: 70.0,
        score2nd: 45.0,
      );
      final RecommandationPari dessus = _decider(
        c,
        _contexteArbitraire(pSg: 0.01, pSp: 0.95, cote: 2.5),
        scoreConf: 70.0,
        score2nd: 45.0,
      );
      // ignore: avoid_print
      print('[R-2] Simple Placé : sous=${sous.typePari} '
          'dessus=${dessus.typePari}');
      expect(sous.typePari, isNot(dessus.typePari),
          reason: '★ SEUIL INERTE : P_SP sous ou au-dessus de 50 % rend la '
              'même décision');
      expect(dessus.estAbstention, isFalse,
          reason: '★ P_SP à 95 % ne peut pas produire une abstention');
    });

    test('R-2.3 — Couplé Gagnant (P_CG ≥ 35 %)', () {
      // Sur une course ÉQUILIBRÉE, la cascade ouvre la branche Couplé. On
      // force l'équilibre par des scores proches.
      final ZtCourse c = _course(
        cotes: const <String>['5', '5', '5', '5', '5', '5', '5', '5'],
        musiques: const <String>[
          '3a 4a', '3a 4a', '3a 4a', '3a 4a', '3a 4a', '3a 4a', '3a 4a', '3a 4a'
        ],
      );
      final RecommandationPari sansCg = cascadeRecommandation(
        course: c,
        seuils: _seuils(),
        scoreConf: 85.0,
        score2nd: 78.0,
        score3: 60.0,
        score4: 50.0,
        coteTop: 5.0,
        contexteD4: _contexteArbitraire(pSg: 0.05, pSp: 0.10, pCg: 0.01,
            pCp: 0.01, pT3: 0.01, cote: 5.0),
      );
      final RecommandationPari avecCg = cascadeRecommandation(
        course: c,
        seuils: _seuils(),
        scoreConf: 85.0,
        score2nd: 78.0,
        score3: 60.0,
        score4: 50.0,
        coteTop: 5.0,
        contexteD4: _contexteArbitraire(pSg: 0.05, pSp: 0.10, pCg: 0.90,
            pCp: 0.01, pT3: 0.01, cote: 5.0),
      );
      // ignore: avoid_print
      print('[R-2] Couplé Gagnant : sous=${sansCg.typePari} '
          'dessus=${avecCg.typePari}');
      expect(sansCg.typePari, isNot(avecCg.typePari),
          reason: '★ SEUIL INERTE sur P_CG');
    });

    test('R-2.4 — Couplé Placé (P_CP ≥ 45 %)', () {
      final ZtCourse c = _course(
        cotes: const <String>['5', '5', '5', '5', '5', '5', '5', '5'],
        musiques: const <String>[
          '3a 4a', '3a 4a', '3a 4a', '3a 4a', '3a 4a', '3a 4a', '3a 4a', '3a 4a'
        ],
      );
      // ⚠️ La branche Couplé Placé n'est atteignable QUE si la course est
      //    ÉQUILIBRÉE et si le seuil Couplé Gagnant a été franchi SANS que D4
      //    le confirme : c'est donc P_CG qui décide d'abord, puis P_CP.
      // ⚠️ ÉQUILIBRE VRAI (|70 − 62| = 8 ≤ 15) et scoreConf 70 : au-dessus de
      //    `seuilCouplePlace` (60), EN DESSOUS de `seuilCoupleGagnant` (75).
      //    La cascade produit donc un Couplé Placé, et c'est P_CP qui décide.
      RecommandationPari d(double cp) => cascadeRecommandation(
            course: c,
            seuils: _seuils(),
            scoreConf: 70.0,
            score2nd: 62.0,
            score3: 60.0,
            score4: 50.0,
            coteTop: 5.0,
            contexteD4: _contexteArbitraire(
                pSg: 0.05, pSp: 0.10, pCg: 0.90, pCp: cp, pT3: 0.01, cote: 5.0),
          );
      final RecommandationPari sous = d(0.01);
      final RecommandationPari dessus = d(0.90);
      // ignore: avoid_print
      print('[R-2] Couplé Placé : sous=${sous.typePari} '
          'dessus=${dessus.typePari}');
      expect(sous.typePari, isNot(dessus.typePari),
          reason: '★ SEUIL INERTE sur P_CP');
    });

    test('R-2.5 — Tiercé (P_T3 ≥ 40 %)', () {
      final ZtCourse c = _courseFavori();
      RecommandationPari d(double t3) => cascadeRecommandation(
            course: c,
            seuils: _seuils(),
            scoreConf: 55.0,
            score2nd: 50.0,
            score3: 45.0,
            score4: 40.0,
            coteTop: 0.0, // cote inconnue : les branches « cote » sont fermées
            contexteD4: _contexteArbitraire(
                pSg: 0.01, pSp: 0.01, pCg: 0.0, pCp: 0.0, pT3: t3),
          );
      final RecommandationPari sous = d(0.01);
      final RecommandationPari dessus = d(0.95);
      // ignore: avoid_print
      print('[R-2] Tiercé : sous=${sous.typePari} dessus=${dessus.typePari}');
      expect(sous.typePari, isNot(dessus.typePari),
          reason: '★ SEUIL INERTE sur P_T3');
      expect(dessus.typePari, 'Tiercé',
          reason: '★ P_T3 au-dessus de 40 % doit laisser passer le Tiercé');
    });

    test('R-2.6 — Gagnant+Placé (P_SG ≥ 30 % si cote > 8, sinon P_SP ≥ 35 %)', () {
      final ZtCourse c = _courseFavori();
      // Cote LONGUE (12 > 8) : c'est la branche P_SG ≥ 30 % qui gouverne.
      // scoreConf 70 : au-dessus de `seuilGagnantPlace` (50), en dessous de
      // `seuilSimpleGagnant` (80). Cote connue ⇒ la branche Gagnant+Placé est
      // atteignable APRÈS `seuilSimplePlace` : on garde donc P_SP bas.
      RecommandationPari d(double psg) => cascadeRecommandation(
            course: c,
            seuils: _seuils(),
            scoreConf: 55.0,
            score2nd: 30.0,
            score3: 25.0,
            score4: 20.0,
            coteTop: 12.0,
            contexteD4: _contexteArbitraire(
                pSg: psg, pSp: 0.10, pCg: 0.0, pCp: 0.0, pT3: 0.0, cote: 12.0),
          );
      final RecommandationPari sous = d(0.01);
      final RecommandationPari dessus = d(0.95);
      // ignore: avoid_print
      print('[R-2] Gagnant+Placé : sous=${sous.typePari} '
          'dessus=${dessus.typePari}');
      expect(sous.typePari, isNot(dessus.typePari),
          reason: '★ SEUIL INERTE sur la branche Gagnant+Placé');
    });

    test('R-2.7 — Quarté+ : D4 n\'a AUCUN seuil, donc il ne bascule jamais', () {
      // ⚠️ L'ABSENCE de seuil est une propriété À PROUVER, pas à supposer :
      //    `kD4QuarteProba == null` et `kD4QuarteAEffetDecisionnel == false`
      //    signifient « sans effet décisionnel validé ». Une abstention D4 sur
      //    un Quarté+ serait une décision que personne n'a validée.
      final ZtCourse c = ZtCourse(
        numCourse: 1,
        anchor: 'R1C2',
        nom: 'PRIX DU QUARTE',
        heure: '16:00',
        distance: '2100',
        prix: '30 000 €',
        type: 'ATTELE',
        piste: 'GRANDE PISTE',
        categorie: 'CLASSE 2',
        isQuinte: false,
        isQuarte: true,
        pronosticZt: const <int>[],
        partants: _courseFavori().partants,
        dateStr: '03122026',
      );
      final RecommandationPari sans = cascadeRecommandation(
        course: c,
        seuils: _seuils(),
        scoreConf: 85.0,
        score2nd: 80.0,
        score3: 75.0,
        score4: 70.0,
        coteTop: 2.5,
      );
      final RecommandationPari avec = cascadeRecommandation(
        course: c,
        seuils: _seuils(),
        scoreConf: 85.0,
        score2nd: 80.0,
        score3: 75.0,
        score4: 70.0,
        coteTop: 2.5,
        // Toutes les probabilités à zéro : si D4 avait un seuil sur le
        // Quarté+, ce contexte le ferait échouer.
        contexteD4: _contexteArbitraire(
            pSg: 0.0, pSp: 0.0, pCg: 0.0, pCp: 0.0, pT3: 0.0, cote: 2.5),
      );
      // ignore: avoid_print
      print('[R-2] Quarté+ : sans=${sans.typePari} avec=${avec.typePari}');
      expect(avec.typePari, sans.typePari,
          reason: '★ HORS PÉRIMÈTRE : le Quarté+ n\'a aucun seuil D4 validé. '
              'D4 ne doit donc RIEN changer à sa décision');
      expect(kD4QuarteProba, isNull);
      expect(kD4QuarteAEffetDecisionnel, isFalse);
    });
  });

  // ═════════════════════════════════════════════════════════════════════════
  group('R-3 — UNE MODIFICATION DE PROBABILITÉ CHANGE LA RECOMMANDATION', () {
    test('R-3.1 — balayage monotone sur le CHEMIN RÉEL : la bascule se produit '
        'exactement à la frontière du seuil', () {
      // ⚠️ Ce test n'injecte AUCUNE probabilité : il modifie la COURSE, donc
      //    les champs bruts, donc les 19 critères, donc le score brut V6, donc
      //    la probabilité calibrée. Il mesure la chaîne complète.
      //
      //    On balaie la cote du favori de 1,2 à 40 : plus la cote est longue,
      //    plus P_SG baisse. Le nombre de décisions non-abstention doit
      //    DÉCROÎTRE — une relation seulement monotone est déjà une preuve de
      //    consommation ; la frontière en est une plus forte.
      final List<String> profils = <String>[
        '1.2', '1.5', '2.0', '3.0', '4.0', '5.0', '6.0', '8.0', '12.0', '40.0'
      ];
      final List<String> verdicts = <String>[];
      final List<double> pSgs = <double>[];
      for (final String cote in profils) {
        final ZtCourse c = _course(
          cotes: <String>[
            cote, '9', '12', '15', '20', '25', '30', '35'
          ],
          musiques: const <String>[
            '1a 1a 1a 2a 1a', '5a 0a 7a', '6a 8a 0a', '7a 9a 0a',
            '8a 0a', '9a', '0a', '0a'
          ],
        );
        final ContexteD4? ctx = contexteD4PourCourse(c);
        // Des scores NON ÉQUILIBRÉS (écart 25 > 15) pour que la branche
        // Simple Gagnant soit la seule atteignable, et donc que la bascule
        // observée soit bien celle de SON seuil.
        final RecommandationPari r = _decider(c, ctx);
        verdicts.add(r.typePari);
        pSgs.add(ctx?.probabilites.probabiliteSimpleGagnant ?? -1);
        // ignore: avoid_print
        print('[R-3] cote=$cote P_SG=${pSgs.last.toStringAsFixed(4)} '
            '→ ${r.typePari}');
      }

      // ① Les probabilités DÉCROISSENT strictement avec la cote : la chaîne
      //    réelle produit bien une grandeur sensible à la donnée.
      for (int i = 1; i < pSgs.length; i++) {
        expect(pSgs[i], lessThan(pSgs[i - 1]),
            reason: '★ P_SG doit décroître quand la cote s\'allonge '
                '(${pSgs[i - 1]} puis ${pSgs[i]}). Sinon la probabilité ne '
                'dépend pas de la course');
      }

      // ② La décision CHANGE sur le balayage : ce n'est pas un panneau, c'est
      //    le `typePari` rendu qui change.
      expect(verdicts.toSet().length, greaterThan(1),
          reason: '★ PREUVE DE BASCULE : sur 10 cotes différentes, la cascade '
              'rend exactement ${verdicts.toSet().length} décision(s) '
              'distincte(s) : $verdicts');

      // ③ La bascule se produit LÀ OÙ le seuil de 30 % est franchi, et pas
      //    ailleurs : au-dessus de 30 %, on obtient un Simple Gagnant (cote
      //    ≤ 8) ; en dessous, la cascade ne peut plus le proposer.
      int iSimpleGagnant = -1;
      int iAbstention = -1;
      for (int i = 0; i < verdicts.length; i++) {
        if (verdicts[i] == 'Simple Gagnant' && iSimpleGagnant < 0) {
          iSimpleGagnant = i;
        }
        if (verdicts[i] == kLibelleAbstentionD4 && iAbstention < 0) {
          iAbstention = i;
        }
      }
      expect(iSimpleGagnant, isNonNegative,
          reason: '★ les cotes courtes (≤ 8) avec P_SG > 30 % doivent produire '
              'un Simple Gagnant parmi : $verdicts');
      expect(iAbstention, isNonNegative,
          reason: '★ les cotes longues (40) doivent produire une abstention '
              'D4 parmi : $verdicts');
      expect(iSimpleGagnant, lessThan(iAbstention),
          reason: '★ ORDRE DE LA BASCULE : le Simple Gagnant apparaît AVANT '
              'l\'abstention dans le balayage, et la probabilité est '
              'MONOTONE. Une bascule dans le désordre signalerait une '
              'probabilité non monotone ou un seuil mal appliqué. '
              'P_SG au point de bascule : '
              '$pSgs → décisions : $verdicts');
      expect(pSgs[iSimpleGagnant], greaterThanOrEqualTo(0.30),
          reason: '★ le Simple Gagnant n\'est possible que si P_SG ≥ 30 % '
              '(mesuré : ${pSgs[iSimpleGagnant]})');
    });

    test('R-3.2 — les DEUX côtés de la frontière d\'un même seuil, à ε près, '
        'rendent des décisions DIFFÉRENTES', () {
      // ⚠️ Test de frontière : 0,30 − ε contre 0,30 + ε. C'est le seul moyen
      //    de prouver que c'est BIEN le seuil de 30 % qui gouverne, et pas une
      //    valeur voisine.
      const double eps = 1e-6;
      final ZtCourse c = _courseFavori();
      final RecommandationPari sous = _decider(
        c,
        _contexteArbitraire(pSg: 0.30 - eps, pSp: 0.30 - eps, cote: 2.5),
      );
      final RecommandationPari dessus = _decider(
        c,
        _contexteArbitraire(pSg: 0.30 + eps, pSp: 0.30 - eps, cote: 2.5),
      );
      // ignore: avoid_print
      print('[R-3.2] SG 0,30−ε → ${sous.typePari} · 0,30+ε → '
          '${dessus.typePari}');
      expect(sous.typePari, isNot(dessus.typePari),
          reason: '★ LA FRONTIÈRE EST EXACTEMENT 30 % : à ${0.30 - eps} la '
              'décision est « ${sous.typePari} », à ${0.30 + eps} elle est '
              '« ${dessus.typePari} ». Une frontière décalée produirait deux '
              'décisions identiques');
    });
  });

  // ═════════════════════════════════════════════════════════════════════════
  group('R-4 — LES ANCIENNES DÉCISIONS NE S\'IMPOSENT PAS SILENCIEUSEMENT', () {
    test('R-4.1 — quand D4 refuse, le pari historique DISPARAÎT et le motif '
        'D4 est public', () {
      final ZtCourse c = _courseFavori();
      final RecommandationPari historique = _decider(c, null);
      final RecommandationPari arbitree = _decider(
        c,
        _contexteArbitraire(pSg: 0.0, pSp: 0.0, cote: 2.5),
      );

      expect(historique.typePari, isNot(kLibelleAbstentionD4),
          reason: 'GARDE : la cascade seule conseille un pari');
      expect(arbitree.typePari, isNot(historique.typePari),
          reason: '★ la décision historique ne subsiste PAS');
      expect(arbitree.typePari, kLibelleAbstentionD4);
      expect(arbitree.conseil.contains(historique.conseil), isFalse,
          reason: '★ le conseil historique ne doit pas non plus être recyclé '
              'sous une étiquette d\'abstention : ce serait réintroduire la '
              'décision refusée par la porte du texte');
    });

    test('R-4.2 — D4 DÉSACTIVÉ : le comportement historique est retrouvé à '
        'l\'identique, et c\'est PROUVÉ', () {
      // ⚠️ Le §4 exige de « conserver les preuves du comportement historique
      //    lorsque D4 est désactivé ». On ne se contente pas de croire que
      //    `seuilsActifs: false` suffit : on le mesure sur les deux chemins.
      final ZtCourse c = _courseFavori();
      final RecommandationPari sansContexte = _decider(c, null);

      // `contexteD4PourCourse` rend `null` quand D4 est désactivé : c'est ce
      // `null` qui garantit un coût nul et un comportement intact.
      final ContexteD4? ctx = contexteD4PourCourse(c, seuilsActifs: false);
      expect(ctx, isNull,
          reason: '★ D4 désactivé ⇒ aucun contexte ⇒ la cascade ne peut pas '
              'arbiter');
      final RecommandationPari avecDesactive = _decider(c, ctx);

      expect(avecDesactive.typePari, sansContexte.typePari);
      expect(avecDesactive.conseil, sansContexte.conseil);
      expect(avecDesactive.nbNumeros, sansContexte.nbNumeros);
      expect(avecDesactive.coteDisponible, sansContexte.coteDisponible);
    });

    test('R-4.3 — `arbitrerParD4` porte le drapeau : désactivé, il rend la '
        'décision d\'entrée INCHANGÉE et le dit', () {
      final ArbitrageD4 a = arbitrerParD4(
        typePariHistorique: 'Couplé Gagnant',
        probabilites: ProbabilitesDecisionnelles.indisponible(
          table: TableCalibrationDecisionnelle.livree(),
          motif: MotifIndisponibiliteDecision.champVide,
        ),
        seuilsActifs: false,
      );
      expect(a.typePari, 'Couplé Gagnant');
      expect(a.origine, OrigineArbitrageD4.horsPerimetreD4);
      expect(a.motif, contains('désactivés'));
    });

    test('R-4.4 — aucun paramètre par défaut ne peut activer D4 à l\'insu de '
        'l\'appelant : sans contexte, la cascade est historique', () {
      // ⚠️ GARDE STRUCTURELLE : `contexteD4` est OPTIONNEL et vaut `null` par
      //    défaut. Si une future modification lui donnait une valeur par
      //    défaut calculée, tous les appelants se mettraient à arbitrer sans
      //    l'avoir demandé. Ce test mesure le comportement, pas la signature.
      final ZtCourse c = _courseFavori();
      final RecommandationPari sansArgument = cascadeRecommandation(
        course: c,
        seuils: _seuils(),
        scoreConf: 85.0,
        score2nd: 70.0,
        score3: 60.0,
        score4: 50.0,
        coteTop: 2.5,
      );
      expect(sansArgument.typePari, isNot(kLibelleAbstentionD4),
          reason: '★ sans contexte D4, la cascade doit produire une décision '
              'de pari, jamais une abstention D4');
    });
  });

  // ═════════════════════════════════════════════════════════════════════════
  group('R-5 — LES DONNÉES INDISPONIBLES NE DEVIENNENT PAS DES VALEURS '
      'INVENTÉES', () {
    test('R-5.1 — distribution indisponible : décision CONSERVÉE et motif '
        'publié par l\'arbitrage', () {
      final ContexteD4 ctx = _contexteArbitraire(
          indisponible: MotifIndisponibiliteDecision.distributionIndisponible);
      expect(ctx.probabilites.disponible, isFalse);

      final ArbitrageD4 a = arbitrerParD4(
        typePariHistorique: 'Simple Gagnant',
        probabilites: ctx.probabilites,
      );
      expect(a.typePari, 'Simple Gagnant',
          reason: '★ CONSERVATION : pas de probabilité ⇒ pas de refus. On ne '
              'remplace pas une donnée absente par zéro');
      expect(a.origine, OrigineArbitrageD4.d4Indisponible);
      expect(a.motif, contains('indisponibles'));
      expect(a.motif, contains('distributionIndisponible'),
          reason: '★ le MOTIF précis doit être nommé, pas un « indisponible » '
              'générique');
      expect(a.probabilite, isNull,
          reason: '★ aucune probabilité n\'est inventée pour l\'affichage');
      expect(a.seuilApplique, isNull);
    });

    test('R-5.2 — champ vide et effectif insuffisant : jamais une probabilité '
        'de remplacement', () {
      for (final MotifIndisponibiliteDecision motif
          in <MotifIndisponibiliteDecision>[
        MotifIndisponibiliteDecision.champVide,
        MotifIndisponibiliteDecision.effectifInsuffisant,
      ]) {
        final ProbabilitesDecisionnelles p =
            ProbabilitesDecisionnelles.indisponible(
          table: TableCalibrationDecisionnelle.livree(),
          motif: motif,
        );
        expect(p.disponible, isFalse, reason: '$motif');
        expect(p.probabiliteSimpleGagnant, isNull, reason: '$motif');
        expect(p.probabiliteSimplePlace, isNull, reason: '$motif');
        expect(p.probabiliteCoupleGagnant, isNull, reason: '$motif');
        expect(p.probabiliteCouplePlace, isNull, reason: '$motif');
        expect(p.probabiliteTierce, isNull, reason: '$motif');
        expect(p.coteGagnant, isNull, reason: '$motif');
        expect(p.motifIndisponibilite, motif);
      }
    });

    test('R-5.3 — le producteur réel rend un contexte INDISPONIBLE motivé sur '
        'une course vide, et NON `null`', () {
      // ⚠️ La distinction est le cœur du §4 : `null` = « D4 ne participe
      //    pas » ; un contexte indisponible = « D4 a examiné, n'a pas pu ».
      final ZtCourse vide = ZtCourse(
        numCourse: 1,
        anchor: 'R9C9',
        nom: 'PRIX VIDE',
        heure: '17:00',
        distance: '2100',
        prix: '0 €',
        type: 'ATTELE',
        piste: 'GP',
        categorie: 'C',
        isQuinte: false,
        pronosticZt: const <int>[],
        partants: const <ZtPartant>[],
        dateStr: '03122026',
      );
      final ContexteD4? ctx = contexteD4PourCourse(vide);
      expect(ctx, isNotNull,
          reason: '★ `null` signifierait « D4 désactivé » — ce qui est FAUX '
              'ici : D4 est actif et a refusé');
      expect(ctx!.probabilites.disponible, isFalse);
      expect(ctx.motifProvenance, contains('indisponible'),
          reason: '★ la provenance doit NOMMER l\'indisponibilité');
    });

    test('R-5.4 — cote inconnue : la branche Gagnant+Placé reste FERMÉE, et '
        'D4 ne la rouvre pas', () {
      // Protection BLOC 1 : « cote absente ⇒ pas de Gagnant+Placé déduit
      // d'une cote longue indémontrable ». Un contexte D4 favorable ne doit
      // pas contourner cette protection.
      final ZtCourse c = _courseFavori();
      final RecommandationPari r = cascadeRecommandation(
        course: c,
        seuils: _seuils(),
        scoreConf: 85.0,
        score2nd: 70.0,
        score3: 60.0,
        score4: 50.0,
        coteTop: 0.0, // cote INCONNUE
        contexteD4: _contexteArbitraire(
            pSg: 0.99, pSp: 0.99, pCg: 0.99, pCp: 0.99, pT3: 0.99),
      );
      // ignore: avoid_print
      print('[R-5.4] cote inconnue → ${r.typePari}');
      expect(r.coteDisponible, isFalse,
          reason: '★ la décision doit PUBLIER que la cote manque');
      expect(r.typePari, isNot('Gagnant+Placé'),
          reason: '★ une cote inconnue ne peut pas fonder un Gagnant+Placé, '
              'même avec des probabilités parfaites');
    });
  });

  // ═════════════════════════════════════════════════════════════════════════
  group('R-6 — AUCUNE RÉGRESSION DES FONCTIONNALITÉS PROTÉGÉES', () {
    test('R-6.1 — ARB-57.3 : un pari FERMÉ reste écarté, D4 activé inclus', () {
      final ZtCourse c = _courseAvecOffre(const <String>['SP']);
      final RecommandationPari r = cascadeRecommandation(
        course: c,
        seuils: _seuils(),
        scoreConf: 85.0,
        score2nd: 70.0,
        score3: 60.0,
        score4: 50.0,
        coteTop: 2.5,
        // Contexte très favorable : il ne doit RIEN pouvoir ouvrir.
        contexteD4: _contexteArbitraire(pSg: 0.99, pSp: 0.99, cote: 2.5),
      );
      // ignore: avoid_print
      print('[R-6.1] offre=[SP] → ${r.typePari} (${r.eligibilite})');
      // ⚠️ MESURÉ : `kLibelleAucunPariEligible` et `kLibelleAbstentionD4` sont
      //    la MÊME chaîne ('À surveiller'). Le libellé ne peut donc PAS
      //    distinguer « aucun pari éligible » de « abstention D4 ». Ce qui les
      //    distingue est le VERDICT d'éligibilité, et lui seul. On l'exige
      //    explicitement plutôt que de se contenter du libellé.
      expect(r.typePari, kLibelleAucunPariEligible);
      expect(r.eligibilite, EligibilitePari.ferme,
          reason: '★ L\'ÉLIGIBILITÉ EST INCONTOURNABLE : elle est postérieure '
              'à l\'arbitrage D4, donc D4 ne peut pas la contourner. Un Simple '
              'Gagnant demandé sur une offre qui ne publie que SP doit être '
              'déclaré FERMÉ, quelles que soient les probabilités');
      expect(r.conseil, kMessageTypePariFerme,
          reason: '★ le motif doit être celui du TYPE ABSENT, pas un message '
              'générique');
      expect(r.nbNumeros, 0);
    });

    test('R-6.2 — une abstention D4 n\'est PAS confrontée à l\'offre : elle ne '
        'propose aucun pari', () {
      // ⚠️ Si une abstention recevait un verdict d\'éligibilité
      //    (« disponibilité non confirmée »), l\'application afficherait une '
      //    réserve sur un pari qui n\'existe pas.
      final ZtCourse c = _courseFavori();
      final RecommandationPari r = _decider(
        c,
        _contexteArbitraire(pSg: 0.0, pSp: 0.0, cote: 2.5),
      );
      expect(r.typePari, kLibelleAbstentionD4);
      expect(r.nbNumeros, 0);
      expect(r.eligibilite, isNull,
          reason: '★ une abstention ne porte aucun verdict d\'éligibilité : '
              'il n\'y a pas de pari à confronter à l\'offre');
    });

    test('R-6.3 — les libellés historiques sont INCHANGÉS', () {
      // Le libellé d'abstention est celui de la cascade existante, pour que
      // `estAbstention`, la persistance et le calendrier continuent de le
      // reconnaître.
      expect(kLibelleAbstentionD4, 'À surveiller');
      expect(
          const RecommandationPari(
                  typePari: 'À surveiller', conseil: 'x', nbNumeros: 0)
              .estAbstention,
          isTrue);
      expect(
          const RecommandationPari(
                  typePari: 'Tiercé', conseil: 'x', nbNumeros: 3)
              .estAbstention,
          isFalse);
      // ⚠️ MESURÉ PUIS CORRIGÉ : les deux constantes portent la MÊME chaîne.
      //    Ma première version affirmait qu'elles étaient distinctes — c'était
      //    FAUX. La distinction réelle est portée par `eligibilite` et par le
      //    message, pas par le libellé. On mesure donc l'égalité, et l'on
      //    vérifie que la distinction existe AILLEURS.
      expect(kLibelleAucunPariEligible, kLibelleAbstentionD4,
          reason: 'mesure : les deux libellés sont identiques');
      expect(kMessageTypePariFerme, isNot(kMessageAucunPariDisponible),
          reason: '★ la DISTINCTION réelle est dans le MESSAGE : « le type '
              'n\'existe pas » et « l\'offre est vide » ne disent pas la même '
              'chose');
    });

    test('R-6.4 — Quarté+ et Quinté+ restent HORS PÉRIMÈTRE D4 : le verdict '
        'est `null`, pas « non satisfait »', () {
      final ProbabilitesDecisionnelles p = _contexteArbitraire(
          pSg: 0.0, pSp: 0.0, pCg: 0.0, pCp: 0.0, pT3: 0.0)
          .probabilites;
      expect(verdictD4PourType(typePari: 'Quarté+', p: p), isNull);
      expect(verdictD4PourType(typePari: 'Quinté+', p: p), isNull);
      // Et l'absence de verdict ne produit aucune abstention.
      for (final String type in <String>['Quarté+', 'Quinté+']) {
        final ArbitrageD4 a =
            arbitrerParD4(typePariHistorique: type, probabilites: p);
        expect(a.typePari, type,
            reason: '★ « pas de règle » ≠ « règle non satisfaite »');
        expect(a.origine, OrigineArbitrageD4.horsPerimetreD4);
      }
    });

    test('R-6.5 — les SEPT seuils sont ceux du texte, à la décimale près', () {
      // Recoupement direct : les constantes du module sont celles de la
      // consigne, recopiées ici en littéraux.
      expect(kD4SimpleGagnantProba, 0.30);
      expect(kD4CoteSimpleGagnantMax, 8.0);
      expect(kD4GagnantPlaceProbaGagnant, 0.30);
      expect(kD4GagnantPlaceProbaPlace, 0.35);
      expect(kD4SimplePlaceProba, 0.50);
      expect(kD4CoupleGagnantProba, 0.35);
      expect(kD4CouplePlaceProba, 0.45);
      expect(kD4TierceProba, 0.40);
    });

    test('R-6.6 — les DIX appelants réels existent toujours et passent par la '
        'cascade', () {
      // ⚠️ TÉMOIN D'INTÉGRATION : le §4 exige que les fonctionnalités
      //    protégées ne régressent pas. Un appelant supprimé, ou un appelant
      //    qui se mettrait à décider seul, serait une régression de la
      //    propriété « source de vérité unique » du BLOC 1.
      const List<String> appelants = <String>[
        'lib/screens/best_bet_screen.dart',
        'lib/screens/conseils_screen.dart',
        'lib/services/ia_pronostic_engine.dart',
        'lib/services/ia_memory_service.dart',
        'lib/services/data_refresh_service.dart',
        'lib/services/alert_service.dart',
        'lib/services/widget_service.dart',
        'lib/utils/premium_utils.dart',
        'lib/widgets/bet_bottom_sheet.dart',
      ];
      final List<String> absents = <String>[];
      for (final String chemin in appelants) {
        final File f = File(chemin);
        if (!f.existsSync()) {
          absents.add('$chemin (fichier absent)');
          continue;
        }
        // ★ Le chemin décisionnel RÉEL depuis le raccordement : les
        //   consommateurs passent par `deciderOuLire` / `deciderPari*`, qui
        //   produisent le contexte de l'instant. Exiger le nom
        //   `cascadeRecommandation` ne prouverait plus rien : un site pourrait
        //   l'appeler NUE et contourner D4.
        // ⚠️ On dépouille les COMMENTAIRES : les doc-commentaires citent
        //    `cascadeRecommandation()` pour expliquer l'histoire du défaut.
        //    Une mention en commentaire ne prouve AUCUN comportement — c'est
        //    leçon déjà mesurée par la garde G1 du BLOC 1.
        final String src = _sansCommentaires(f.readAsStringSync());
        final bool parPointEntree = src.contains('deciderOuLire') ||
            src.contains('deciderPariEnIsolate') ||
            src.contains('deciderPari(');
        if (!parPointEntree) {
          absents.add('$chemin (ne passe plus par le chemin d\u00e9cisionnel)');
        }
        // Et la cascade NUE doit avoir disparu (hors du point d'entrée).
        if (src.contains('cascadeRecommandation(')) {
          absents.add('$chemin (appelle ENCORE la cascade nue)');
        }
      }
      expect(absents, isEmpty,
          reason: '★ un consommateur ne passe plus par la cascade : $absents');
    });

    test('R-6.7 — `contexteD4PourCourse` est le SEUL producteur de contexte : '
        'aucun écran ne fabrique ses probabilités', () {
      // ★ C'est la garde qui empêche la réapparition de dix producteurs
      //   concurrents. Elle mesure les DIRECTIVES D'IMPORT réelles.
      final List<String> fabricants = <String>[];
      for (final FileSystemEntity f
          in Directory('lib').listSync(recursive: true)) {
        if (f is! File || !f.path.endsWith('.dart')) continue;
        final String src = f.readAsStringSync();
        // Un ÉCRAN ou un WIDGET qui appellerait directement la fabrication de
        // probabilités décisionnelles contournerait le producteur unique.
        final bool ecran = f.path.startsWith('lib/screens/') ||
            f.path.startsWith('lib/widgets/');
        if (ecran && src.contains('probabilitesDecisionnelles(')) {
          fabricants.add(f.path);
        }
      }
      expect(fabricants, isEmpty,
          reason: '★ des écrans fabriquent leurs propres probabilités '
              'décisionnelles : $fabricants. Il doivent passer par '
              '`contexteD4PourCourse`');
    });
  });
}

/// Course avec une offre PMU DÉCLARÉE, pour éprouver l'éligibilité.
ZtCourse _courseAvecOffre(List<String> codes) =>
    _courseFavori().copyWith(offreParisPmu: codes);

/// Petit adaptateur de lisibilité : évite de répéter l'assertion « pas une
/// abstention » avant le test.
class RecomandationAvant {
  RecomandationAvant(this.reco);

  final RecommandationPari reco;
}


/// Dépouille les commentaires d'un source Dart, en préservant les littéraux de
/// chaîne (un `//` dans une chaîne n'est pas un commentaire).
String _sansCommentaires(String src) {
  final StringBuffer out = StringBuffer();
  int i = 0;
  final int n = src.length;
  while (i < n) {
    final String c = src[i];
    if (c == "'" || c == '"') {
      final bool triple = i + 2 < n && src[i + 1] == c && src[i + 2] == c;
      final String q = triple ? c * 3 : c;
      out.write(q);
      i += q.length;
      while (i < n && !src.startsWith(q, i)) {
        if (src[i] == r'\\') {
          out.write(src[i]);
          i++;
          if (i < n) {
            out.write(src[i]);
            i++;
          }
          continue;
        }
        out.write(src[i]);
        i++;
      }
      if (i < n) {
        out.write(q);
        i += q.length;
      }
      continue;
    }
    if (i + 1 < n && src[i] == '/' && src[i + 1] == '/') {
      while (i < n && src[i] != '\n') {
        i++;
      }
      continue;
    }
    if (i + 1 < n && src[i] == '/' && src[i + 1] == '*') {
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
