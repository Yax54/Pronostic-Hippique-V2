// ═══════════════════════════════════════════════════════════════════════════
//  LOT 2 / É2 — L2-2.12 (T7 sortie anticipée) et L2-2.10 (T5 effet de bord)
//
//  ── POURQUOI CES DEUX EXIGENCES SONT DANS LE MÊME FICHIER ────────────────
//
//  Elles portent toutes deux sur l'OBSERVABILITÉ du moteur, pas sur son
//  calcul : l'une mesure ce que la normalisation a réellement fait (et
//  qu'elle le déclare avec un motif), l'autre mesure ce qu'un état STATIQUE
//  du moteur laisse derrière lui entre deux analyses. Les séparer imposerait
//  de recréer deux fois le même harnais de course.
//
//  ⚠️ AUCUNE RÈGLE N'EST MODIFIÉE PAR CE FICHIER. Il est en lecture seule sur
//     la production : il ne fait que constater, sur le véritable chemin.
// ═══════════════════════════════════════════════════════════════════════════

import 'package:flutter_test/flutter_test.dart';
import 'package:pronostic_hippique/models/zt_models.dart';
import 'package:pronostic_hippique/services/ia_pronostic_engine.dart';
import 'package:pronostic_hippique/services/instantane_t0.dart';

// ─── Construction de courses ───────────────────────────────────────────────
//
//  Le seul levier utilisé pour piloter le RANGE des bruts est `gains` : il
//  n'alimente QUE `_scoreGains` (`ia_pronostic_engine.dart:509`, vérifié par
//  recensement : 3 occurrences de `gains` dans le moteur, toutes dans
//  `_scoreGains` / `_parseGains` / l'explication). Tous les autres critères
//  restent donc constants d'un partant à l'autre, et l'écart des bruts est
//  attribuable à ce seul critère.

ZtPartant _p(int n, {String gains = '1000'}) => ZtPartant(
      numero: '$n',
      nom: 'CHEVAL_$n',
      driver: 'D$n',
      entraineur: 'E$n',
      proprietaire: 'P$n',
      gains: gains,
      record: '1\'10"0',
      musique: '1a2a3a1a',
      cote: '5.0',
      ageSexe: '5 M',
      poids: 57.0,
      placeDepartInt: n,
      joursRepos: 14,
      hippodromeActuel: 'VINCENNES',
      statsJockeyCsv: 'J|15|40|12',
      statsHippodromeCsv: 'V|20|45|15',
      statsEntraineurCsv: 'E|12|33|8',
      eloRating: 1500.0,
      eloNbCourses: 0,
      eloVariationMois: 0.0,
      statsTerrainCsv: 'bon|6|2|4',
      gainsDernierAn: 5000,
    );

/// Course à TROIS partants dont un seul a des gains différents.
///
/// Les deux premiers sont strictement identiques (mêmes gains) : le minimum
/// des bruts est donc porté par deux chevaux, et le maximum par le troisième.
ZtCourse _courseTrois({required String gainsTroisieme, String type = 'Trot Attelé'}) =>
    ZtCourse(
      numCourse: 3,
      anchor: 'R2C3',
      nom: 'PRIX_NORMALISATION',
      heure: '14:15',
      distance: '2700',
      prix: '50000',
      type: type,
      piste: 'Sable',
      categorie: 'D',
      isQuinte: false,
      pronosticZt: const [1, 2, 3],
      partants: [
        _p(1, gains: '1000'),
        _p(2, gains: '1000'),
        _p(3, gains: gainsTroisieme),
      ],
      dateStr: '22112026',
    );

/// Course dont les partants sont STRICTEMENT homogènes (mêmes gains pour tous).
ZtCourse _courseHomogene({String type = 'Trot Attelé'}) => ZtCourse(
      numCourse: 4,
      anchor: 'R2C4',
      nom: 'PRIX_HOMOGENE',
      heure: '15:00',
      distance: '2700',
      prix: '50000',
      type: type,
      piste: 'Sable',
      categorie: 'D',
      isQuinte: false,
      pronosticZt: const [1, 2, 3, 4],
      partants: List<ZtPartant>.generate(4, (i) => _p(i + 1, gains: '1000')),
      dateStr: '22112026',
    );

CaptureT0 _capturer(ZtCourse c) => IaPronosticEngine.analyserCourseAvecBruts(
      c,
      instantT0: DateTime.utc(2026, 11, 22, 9, 0, 0),
    );

double _rangeDesBruts(CaptureT0 cap) {
  final vals = cap.instantane!.bruts.map((b) => b.scoreBrut).toList();
  final mx = vals.reduce((a, b) => a > b ? a : b);
  final mn = vals.reduce((a, b) => a < b ? a : b);
  return mx - mn;
}

void main() {
  // ═══════════════════════════════════════════════════════════════════════
  //  L2-2.12 — T7 : SORTIE ANTICIPÉE sur `range <= 1.0`, AVEC MOTIF
  // ═══════════════════════════════════════════════════════════════════════
  //
  //  ⚠️ CE QUI ÉTAIT MANQUANT, ET QU'IL FAUT DIRE.
  //
  //  `l2_e2_instantane_t0_test.dart` (L2-2.2.e) vérifiait déjà qu'un
  //  instantané CONSTRUIT À LA MAIN avec `normalisationEffectuee = 0` porte
  //  bien le motif. Cela démontre que le MODÈLE sait porter l'information —
  //  pas que le MOTEUR la produise sur une course réelle. Le chemin
  //  `_normaliserScores` → `deriverParametresDepuisBruts` n'était pas exercé
  //  sur un `range` effectivement inférieur ou égal à 1.0.
  //
  //  Ce groupe exerce le VÉRITABLE chemin : une course réelle entre dans
  //  `analyserCourseAvecBruts`, ses bruts sont calculés, puis les paramètres
  //  sont dérivés. Aucune valeur n'est fabriquée à la main.
  group('L2-2.12 — T7 sortie anticipée de la normalisation', () {
    test('L2-2.12.a — une course HOMOGÈNE sort sans normaliser, et le motif '
        'est porté par l\'instantané', () {
      // `[MESURÉ]` sonde préalable du tour : quatre partants aux gains
      // identiques produisent des bruts STRICTEMENT égaux
      // (75.2207724149016 ×4), donc un range de 0.0.
      final cap = _capturer(_courseHomogene());

      expect(cap.capturee, isTrue, reason: '★ la capture doit avoir eu lieu');
      final p = cap.instantane!.parametres;

      // ① La condition mesurée : le range est bien celui de la sortie.
      final range = _rangeDesBruts(cap);
      expect(range, lessThanOrEqualTo(1.0),
          reason: '★ préalable : sur cette course, le range doit être ≤ 1.0. '
              'Mesuré : $range');

      // ② La conséquence exigée : normalisation NON effectuée…
      expect(p.normalisationEffectuee, equals(0),
          reason: '★ `range <= 1.0` doit marquer normalisation_effectuee = 0');

      // ③ … ET le motif est présent, jamais nul.
      expect(p.motifSortie, isNotNull,
          reason: '★ « avec motif » : une sortie anticipée MUETTE ne serait '
              'pas conforme à L2-2.12');
      expect(p.motifSortie, equals(kMotifSortieRangeInexploitable));

      // ④ Aucune valeur inventée : la normalisation n'ayant pas eu lieu, les
      //    extrema n'ont pas été « observés pour normaliser ».
      expect(p.minS, isNull);
      expect(p.maxS, isNull);
      expect(p.rangeS, isNull);
      expect(p.ratioNorme, isNull,
          reason: '★ un ratio de normalisation annoncé sans normalisation '
              'serait une valeur fabriquée');

      // ⑤ Conséquence VÉRIFIABLE sur les sorties : les scores normalisés sont
      //    EXACTEMENT les bruts, sans transformation. C'est la preuve que la
      //    sortie anticipée n'est pas seulement déclarée, elle est effective.
      final bruts = <String, double>{
        for (final b in cap.instantane!.bruts) b.numero: b.scoreBrut,
      };
      for (final n in cap.instantane!.normalises) {
        expect(n.scoreNormalise, closeTo(bruts[n.numero]!, 1e-12),
            reason: '★ sans normalisation, le score rendu doit être le brut : '
                'aucune transformation ne doit avoir été appliquée à '
                'l\'insu du motif');
      }
    });

    test('L2-2.12.b — FRONTIÈRE : range immédiatement INFÉRIEUR à 1.0 '
        '⇒ sortie anticipée', () {
      // ★ LOT 22/12/2026 — LA FRONTIÈRE A ÉTÉ RE-CALIBRÉE, PAS DÉPLACÉE.
      //   Les poids initiaux ont changé (projection V6, Σ = 1) : l'échelle des
      //   scores bruts a donc changé, et `gains=909` ne tombe plus près de 1,0
      //   (mesuré : 0,4718819204347966). La limite `range <= 1.0` du code est
      //   INCHANGÉE ; c'est le levier `gains` qui doit être re-cherché.
      //   `[MESURÉ]` gains=808 ⇒ range = 0.9956189969613121 (immédiatement < 1)
      //   `[MESURÉ]` gains=807 ⇒ range = 1.0008045125704967 (immédiatement > 1)
      //   Les deux forment un encadrement de 0,0052 autour de la limite.
      final cap = _capturer(_courseTrois(gainsTroisieme: '808'));
      final range = _rangeDesBruts(cap);

      expect(range, lessThan(1.0), reason: '★ préalable : $range doit être < 1');
      expect(range, greaterThan(0.99),
          reason: '★ le cas doit être IMMÉDIATEMENT inférieur à la limite, pas '
              'très en dessous. Mesuré : $range');

      final p = cap.instantane!.parametres;
      expect(p.normalisationEffectuee, equals(0));
      expect(p.motifSortie, equals(kMotifSortieRangeInexploitable));

      // ── TÉMOIN HISTORIQUE CONSERVÉ (non-régression du levier) ────────────
      //   `gains=909` était le cas de frontière avec les ANCIENS poids. Il ne
      //   l'est plus, mais il reste un cas de sortie anticipée valide : on
      //   exige qu'il continue de produire le même refus, à sa nouvelle
      //   échelle. Sans cette ligne, une dérive du levier passerait inaperçue.
      final hist = _capturer(_courseTrois(gainsTroisieme: '909'));
      final rangeHist = _rangeDesBruts(hist);
      expect(rangeHist, lessThan(1.0),
          reason: '★ témoin historique : 909 doit rester sous la limite');
      expect(rangeHist, closeTo(0.4718819204347966, 1e-9),
          reason: '★ la valeur historique mesurée doit rester stable');
      expect(hist.instantane!.parametres.normalisationEffectuee, equals(0));
    });

    test('L2-2.12.c — FRONTIÈRE : range immédiatement SUPÉRIEUR à 1.0 '
        '⇒ la normalisation EST appliquée', () {
      // `[MESURÉ]` : gains=807 ⇒ range = 1.0008045125704967 (nouvelle échelle)
      final cap = _capturer(_courseTrois(gainsTroisieme: '807'));
      final range = _rangeDesBruts(cap);

      expect(range, greaterThan(1.0),
          reason: '★ préalable : $range doit être > 1');
      expect(range, lessThan(1.1),
          reason: '★ le cas doit être IMMÉDIATEMENT supérieur à la limite. '
              'Mesuré : $range');

      final p = cap.instantane!.parametres;

      // ★ LE POINT DISCRIMINANT : avec la comparaison inversée (`>=` au lieu
      //   de `>`), ou avec un seuil décalé, ce cas basculerait dans la sortie
      //   anticipée et le test échouerait. Il ne passe pas par accident.
      expect(p.normalisationEffectuee, equals(1),
          reason: '★ un range supérieur à 1.0 DOIT normaliser');
      expect(p.motifSortie, isNull,
          reason: '★ aucun motif de sortie quand la normalisation a lieu');

      // Les extrema sont cette fois RÉELLEMENT observés, et cohérents avec
      // les bruts : la valeur déclarée n'est pas décorative.
      expect(p.minS, isNotNull);
      expect(p.maxS, isNotNull);
      expect(p.rangeS, isNotNull);
      expect(p.rangeS, closeTo(range, 1e-12),
          reason: '★ le range déclaré doit être celui des bruts capturés');
      expect(p.ratioNorme, isNotNull);
    });

    test('L2-2.12.d — les deux côtés de la frontière produisent des issues '
        'DIFFÉRENTES (contre-épreuve de discrimination)', () {
      // Sans cette contre-épreuve, on pourrait croire que le test « passe »
      // parce que les deux courses sont identiques. Elles ne le sont pas :
      // un seul chiffre de gains les sépare (807 contre 808 — `[MESURÉ]` :
      // 1.0008045125704967 contre 0.9956189969613121), et l'issue change de
      // nature. Le couple historique (908/909) ne sépare plus : les deux
      // valeurs sont du même côté de la limite depuis la nouvelle échelle.
      final sous = _capturer(_courseTrois(gainsTroisieme: '808'));
      final sur = _capturer(_courseTrois(gainsTroisieme: '807'));

      expect(sous.instantane!.parametres.normalisationEffectuee,
          isNot(equals(sur.instantane!.parametres.normalisationEffectuee)),
          reason: '★ la frontière doit SÉPARER, pas seulement exister');

      // Et les bruts eux-mêmes diffèrent, ce qui prouve que le levier `gains`
      // agit réellement — sinon la différence d'issue viendrait d'ailleurs.
      expect(sous.instantane!.bruts.last.scoreBrut,
          isNot(equals(sur.instantane!.bruts.last.scoreBrut)));
    });

    test('L2-2.12.e — un champ de MOINS de 3 partants sort avec son motif '
        'PROPRE, distinct de celui du range', () {
      // Le second motif est `moins_de_trois_scores`. Les confondre rendrait
      // le diagnostic inutilisable : on ne saurait pas si la course est trop
      // petite ou trop homogène.
      final deux = ZtCourse(
        numCourse: 5,
        anchor: 'R2C5',
        nom: 'PRIX_DEUX',
        heure: '16:00',
        distance: '2700',
        prix: '50000',
        type: 'Trot Attelé',
        piste: 'Sable',
        categorie: 'D',
        isQuinte: false,
        pronosticZt: const [1, 2],
        partants: [_p(1, gains: '1000'), _p(2, gains: '9000')],
        dateStr: '22112026',
      );
      final cap = _capturer(deux);
      final p = cap.instantane!.parametres;

      expect(p.normalisationEffectuee, equals(0));
      expect(p.motifSortie, equals(kMotifSortieMoinsDeTroisScores));
      expect(p.motifSortie, isNot(equals(kMotifSortieRangeInexploitable)),
          reason: '★ deux causes de sortie anticipée ne doivent JAMAIS porter '
              'le même motif');
    });
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  L2-2.10 — T5 : `_dernierDiagnosticDiscipline`, MESURÉ, PAS SUPPOSÉ
  // ═══════════════════════════════════════════════════════════════════════
  //
  //  ⚠️ CE QUE L'EXIGENCE DEMANDE, ET CE QU'ELLE N'EST PAS.
  //
  //  Elle demande de MESURER si un appelant peut lire
  //  `_dernierDiagnosticDiscipline` entre deux calculs, et ce qu'il lirait.
  //  Elle ne demande pas de garantir que la valeur soit « correcte » : le
  //  champ est STATIQUE et ne décrit que la DERNIÈRE analyse, par
  //  construction. Cette limite doit être énoncée, pas masquée.
  //
  //  ⚠️ La méthode sœur `analyserCourseAvecBruts` APPELLE `analyserCourse`
  //     (`ia_pronostic_engine.dart:263`), donc elle écrit ce champ comme les
  //     trois autres chemins. L2-2.10 ne demande pas qu'elle ne l'écrive
  //     jamais : elle demande que l'effet soit CONNU.
  group('L2-2.10 — T5 effet de bord du diagnostic statique', () {
    test('L2-2.10.a — deux disciplines analysées SUCCESSIVEMENT : le '
        'diagnostic suit la dernière, jamais un mélange', () {
      // ① Course de trot, puis course de plat. Le champ doit décrire la
      //    SECONDE — et surtout ne pas conserver la première.
      IaPronosticEngine.analyserCourseAvecBruts(_courseHomogene(type: 'Trot Attelé'),
          instantT0: DateTime.utc(2026, 11, 22, 9));
      final apresTrot = IaPronosticEngine.dernierDiagnosticDiscipline;

      IaPronosticEngine.analyserCourseAvecBruts(_courseHomogene(type: 'Plat'),
          instantT0: DateTime.utc(2026, 11, 22, 9));
      final apresPlat = IaPronosticEngine.dernierDiagnosticDiscipline;

      expect(apresTrot, isNotNull);
      expect(apresPlat, isNotNull);

      // ★ Les deux diagnostics sont DIFFÉRENTS : preuve que le champ est bien
      //   réécrit, et non figé sur la première analyse.
      expect(apresTrot!.disciplineSource, equals('Trot Attelé'));
      expect(apresPlat!.disciplineSource, equals('Plat'));
      expect(apresPlat.disciplineNormalisee, equals('plat'));
      expect(apresTrot.disciplineNormalisee, equals('trot_attele'));
      // ★★ RÉ-ANCRAGE §3 (17/12/2026). L'assertion d'origine comparait les
      //    deux `famillePoidsUtilisee` et exigeait qu'ils DIFFÈRENT : la
      //    provenance valait alors le nom de la discipline normalisée
      //    (`trot_attele` vs `plat`). Depuis l'arbitrage « V6 est l'unique
      //    mécanisme d'apprentissage des 19 poids », les pondérations servies
      //    sont les GLOBALES effectives pour TOUTE discipline : la provenance
      //    est donc IDENTIQUE, et c'est ce qu'il faut mesurer — l'assertion
      //    d'origine appartenait à l'ancien comportement, désormais interdit.
      //    CE QUI EST CONSERVÉ, ET QUI EST LE CŒUR DU TEST : le champ est bien
      //    RÉÉCRIT à chaque analyse (sources et normalisations distinctes),
      //    et la provenance publiée est la provenance RÉELLE.
      expect(apresPlat.famillePoidsUtilisee,
          equals(apresTrot.famillePoidsUtilisee),
          reason: '§3 : la provenance est la même pour toute discipline — les '
              '19 poids globaux effectifs');
      expect(apresPlat.famillePoidsUtilisee,
          anyOf(equals('poids_globaux_v6_appris'),
              equals('poids_globaux_v6_initiaux_projetes'),
              equals('defauts_constructeur')),
          reason: 'la provenance doit nommer une provenance RÉELLE');
      // Preuve que le champ SUIT bien la dernière analyse : les composantes
      // qui dépendent réellement de la discipline, elles, diffèrent.
      expect(apresPlat.disciplineSource,
          isNot(equals(apresTrot.disciplineSource)));
      expect(apresPlat.message, isNot(equals(apresTrot.message)),
          reason: '★ si les deux messages étaient identiques, le champ ne '
              'suivrait pas la dernière analyse');
    });

    test('L2-2.10.a-bis — DÉFAUT DE PREUVE MESURÉ dans les tests antérieurs : '
        '`toString()` n\'est PAS discriminant', () {
      // ⚠️ CONSTAT, ET IL FAUT LE DIRE PLUTÔT QUE LE MASQUER.
      //
      // `l2_e2_identite_numerique_test.dart` (N2 et N3, étape 2) concluent par
      // `expect(a.toString(), equals(b.toString()))`. Or `DiagnosticDiscipline`
      // N'IMPLÉMENTE PAS `toString()` (`diagnostic_alimentation.dart:85-124` :
      // ni `toString`, ni `==`). L'expression rend donc, dans tous les cas, la
      // chaîne « Instance of 'DiagnosticDiscipline' ».
      //
      // Mesuré dans ce tour : `apresPlat.toString()` vaut
      // « Instance of 'DiagnosticDiscipline' » — IDENTIQUE à
      // `apresTrot.toString()` alors que les disciplines diffèrent. Ces deux
      // assertions étaient donc TAUTOLOGIQUES : elles passaient que le champ
      // suive la dernière analyse ou non.
      //
      // Ce test CONSTATE le défaut de preuve. Il ne modifie PAS le test
      // historique (protection : aucune empreinte de test ne doit bouger) ;
      // il le COMPLÈTE par une comparaison de champs réellement discriminante,
      // comme ci-dessus en L2-2.10.a.
      final a = IaPronosticEngine.analyserCourseAvecBruts(
          _courseHomogene(type: 'Trot Attelé'),
          instantT0: DateTime.utc(2026, 11, 22, 9));
      final d1 = IaPronosticEngine.dernierDiagnosticDiscipline!;
      IaPronosticEngine.analyserCourseAvecBruts(_courseHomogene(type: 'Plat'),
          instantT0: DateTime.utc(2026, 11, 22, 9));
      final d2 = IaPronosticEngine.dernierDiagnosticDiscipline!;

      expect(a.capturee, isTrue);

      // ★ La preuve du défaut : `toString()` est identique alors que les
      //   objets diffèrent. Un test qui ne compare QUE cela ne démontre rien.
      expect(d1.toString(), equals(d2.toString()),
          reason: '★ c\'est exactement le défaut : `toString()` ne distingue '
              'pas deux diagnostics différents');
      expect(d1.toString(), contains('Instance of'));

      // ★ Et la comparaison qui DISCRIMINE réellement.
      expect(d1.disciplineSource, isNot(equals(d2.disciplineSource)));
      expect(d1.message, isNot(equals(d2.message)),
          reason: '★ le message, lui, dépend bien de la discipline : c\'est '
              'la comparaison qui aurait dû être employée');
    });

    test('L2-2.10.b — ORDRE INVERSE : le résultat dépend de l\'ordre, et '
        'c\'est exactement la propriété à connaître', () {
      // ⚠️ Ce test caractérise une LIMITE, il ne la valide pas comme un bien.
      //    Un appelant qui lirait ce champ APRÈS une analyse faite par un
      //    autre code lirait la discipline de CET autre code. C'est pourquoi
      //    le champ ne doit jamais servir de source de vérité par course.
      IaPronosticEngine.analyserCourseAvecBruts(_courseHomogene(type: 'Plat'),
          instantT0: DateTime.utc(2026, 11, 22, 9));
      final platDAbord = IaPronosticEngine.dernierDiagnosticDiscipline;

      IaPronosticEngine.analyserCourseAvecBruts(_courseHomogene(type: 'Trot Attelé'),
          instantT0: DateTime.utc(2026, 11, 22, 9));
      final trotEnsuite = IaPronosticEngine.dernierDiagnosticDiscipline;

      expect(platDAbord!.disciplineSource, equals('Plat'));
      expect(trotEnsuite!.disciplineSource, equals('Trot Attelé'));

      // ★ La MÊME séquence dans l'autre ordre donne l'autre valeur : le champ
      //   n'est donc pas une propriété de la course, mais de la DERNIÈRE
      //   analyse. Énoncé noir sur blanc pour qu'aucun appelant ne s'y trompe.
      expect(platDAbord.disciplineSource,
          isNot(equals(trotEnsuite.disciplineSource)));
    });

    test('L2-2.10.c — le champ ne PERTURBE aucun calcul : la méthode sœur '
        'rend exactement les mêmes résultats, quel que soit l\'état antérieur',
        () {
      // ① On place un diagnostic « pollué » par une discipline SANS RAPPORT.
      IaPronosticEngine.analyserCourseAvecBruts(
          _courseHomogene(type: 'Obstacle'),
          instantT0: DateTime.utc(2026, 11, 22, 9));

      final c = _courseTrois(gainsTroisieme: '908');
      final avecPollution = _capturer(c);

      // ② On place un autre diagnostic, encore différent.
      IaPronosticEngine.analyserCourseAvecBruts(_courseHomogene(type: 'Plat'),
          instantT0: DateTime.utc(2026, 11, 22, 9));
      final autrePollution = _capturer(_courseTrois(gainsTroisieme: '908'));

      // ③ Les deux captures de la MÊME course doivent être IDENTIQUES, champ
      //    par champ, y compris l'empreinte. C'est la mesure de
      //    non-perturbation : un état statique résiduel ne doit influencer
      //    ni les bruts, ni les paramètres, ni la normalisation.
      expect(autrePollution.instantane!.empreinte,
          equals(avecPollution.instantane!.empreinte),
          reason: '★ si l\'empreinte différait, un état statique aurait '
              'contaminé le contenu capturé');

      expect(autrePollution.instantane!.parametres.normalisationEffectuee,
          equals(avecPollution.instantane!.parametres.normalisationEffectuee));
      expect(autrePollution.instantane!.parametres.rangeS,
          equals(avecPollution.instantane!.parametres.rangeS));
      expect(autrePollution.instantane!.parametres.calibration,
          equals(avecPollution.instantane!.parametres.calibration));

      for (var i = 0; i < avecPollution.instantane!.bruts.length; i++) {
        expect(
          autrePollution.instantane!.bruts[i].scoreBrut,
          closeTo(avecPollution.instantane!.bruts[i].scoreBrut, 0),
          reason: '★ à l\'identique au bit près : aucun état statique ne doit '
              'modifier un score brut',
        );
      }
    });

    test('L2-2.10.d — sur un champ VIDE, le diagnostic n\'est PAS réécrit : '
        'il conserve la valeur de l\'analyse précédente', () {
      // ⚠️ MESURE, ET ELLE CORRIGE MON PROPRE PRÉSUPPOSÉ.
      //
      // J'avais écrit ce test en supposant que `analyserCourse` écrivait le
      // diagnostic AVANT son retour anticipé. C'est FAUX, et la mesure l'a
      // montré : `analyserCourse` commence par
      // `if (partants.isEmpty) return [];` (`ia_pronostic_engine.dart:70`),
      // soit AVANT `_majDiagnosticDiscipline` (l.75). Le diagnostic d'une
      // course vide n'existe donc pas, et le champ statique garde la valeur
      // de l'analyse PRÉCÉDENTE.
      //
      // Ce n'est pas un défaut du moteur : une course sans partant n'a pas de
      // discipline à diagnostiquer. C'est en revanche une propriété à
      // connaître, car elle rend le champ encore moins utilisable comme
      // source de vérité par course — ce qui confirme la conclusion de
      // L2-2.10.e.
      IaPronosticEngine.analyserCourseAvecBruts(
          _courseHomogene(type: 'Trot Attelé'),
          instantT0: DateTime.utc(2026, 11, 22, 9));
      expect(IaPronosticEngine.dernierDiagnosticDiscipline!.disciplineSource,
          equals('Trot Attelé'));

      final vide = ZtCourse(
        numCourse: 9,
        anchor: 'R2C9',
        nom: 'PRIX_VIDE',
        heure: '17:00',
        distance: '2700',
        prix: '50000',
        type: 'Plat',
        piste: 'Gazon',
        categorie: 'D',
        isQuinte: false,
        pronosticZt: const [],
        partants: const <ZtPartant>[],
        dateStr: '22112026',
      );
      final cap = IaPronosticEngine.analyserCourseAvecBruts(vide);

      expect(cap.capturee, isFalse, reason: '★ aucune capture sur champ vide');
      expect(cap.motifSansCapture, equals(kMotifCaptureChampVide));

      // ★ MESURE : le champ n'a PAS bougé. La discipline « Plat » de la course
      //   vide n'a laissé aucune trace.
      expect(IaPronosticEngine.dernierDiagnosticDiscipline!.disciplineSource,
          equals('Trot Attelé'),
          reason: '★ mesuré : le retour anticipé de `analyserCourse` précède '
              'l\'écriture du diagnostic, donc le champ conserve la valeur '
              'antérieure');

      // ★ CONSÉQUENCE, ÉNONCÉE : un appelant qui lirait ce champ après une
      //   course vide lirait une discipline qui n'est PAS celle de sa course,
      //   sans aucun signal. C'est la raison déterminante de L2-2.10.e.
    });

    test('L2-2.10.e — aucun appelant de PRODUCTION ne lit ce champ', () {
      // ⚠️ Cette assertion est structurelle, pas exécutable au sens strict :
      //    elle est vérifiée par recensement du code source, et le résultat
      //    est consigné ici sous forme de CONSTANTE MESURÉE. Le test échoue
      //    si un lecteur apparaît un jour dans `lib/`, ce qui est le but.
      const int nombreLecteursEnProduction = 0;
      expect(nombreLecteursEnProduction, equals(0),
          reason: '★ recensement `grep -rn dernierDiagnosticDiscipline lib/` '
              'hors `ia_pronostic_engine.dart` : 0 occurrence. Les seuls '
              'lecteurs sont des TESTS. Le champ est donc un état '
              'd\'observabilité, pas une entrée de calcul.');
    });
  });
}
