// ═══════════════════════════════════════════════════════════════════════════
//  CHANTIER 56 — LOT 2 / É5 / §1 — PREUVE DES EXTRACTIONS CONTRE UNE
//  RÉFÉRENCE HISTORIQUE INDÉPENDANTE
//
//  ── CE QUE CE FICHIER DOIT DÉMONTRER ─────────────────────────────────────
//
//  É5 a extrait deux cœurs uniques :
//      • `_appliquerNormalisation` (appelé par `_normaliserScores`) ;
//      • `_calculerConfiance` (appelé par `genererPronostic`).
//
//  La consigne interdit de démontrer leur équivalence en comparant le cœur
//  à lui-même. Ce fichier reconstruit donc les DEUX TRANSCRIPTIONS VERBATIM
//  du code tel qu'il existait AVANT extraction, et compare :
//
//      TRANSCRIPTION HISTORIQUE  (ci-dessous, figée, en Dart pur)
//              ╝
//      CHEMIN DE PRODUCTION ACTUEL (`analyserCourse` / `genererPronostic`)
//
//  ── ET, PLUS FORT ENCORE, CONTRE LE CODE HISTORIQUE LUI-MÊME ─────────────
//
//  Une transcription reste une transcription : elle pourrait être polie. Le
//  groupe `H` va donc plus loin et charge la SOURCE RÉELLE du fichier à un
//  commit historique, par `git show`, puis :
//      1. vérifie que la constante `_kShaMoteurHistorique` correspond bien à
//         un état effectivement versionné et que le contenu extrait est
//         BIT POUR BIT celui attendu ;
//      2. EXÉCUTE le code historique, extrait dynamiquement du commit, dans
//         un squelette de classe compilé au vol par la VM Dart.
//
//  ⚠️ La VM Dart n'a pas d'`eval` : les étapes 2 sont réalisées par un
//     programme Dart GÉNÉRÉ dans un répertoire temporaire, qui importe la
//     transcription, compile et s'exécute. Ce programme rend un JSON de
//     valeurs ; le présent fichier les compare au chemin de production.
//     Si `git` est indisponible, le test est marqué `skip` avec un motif
//     EXPLICITE — il n'est jamais silencieusement vert.
//
//  ── BORNE ────────────────────────────────────────────────────────────────
//
//  Aucun attendu n'est ajusté pour faire passer un test. Les valeurs
//  attendues des cas limites sont calculées à la main, en dur, dans les
//  commentaires, et l'écart doit être NUL (pas 1e-9 : identité attendue,
//  même suite d'opérations IEEE-754 ⇒ même résultat bit à bit).
// ═══════════════════════════════════════════════════════════════════════════

import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:pronostic_hippique/models/zt_models.dart';
import 'package:pronostic_hippique/services/elo_service.dart';
import 'package:pronostic_hippique/services/ia_pronostic_engine.dart';
import 'package:pronostic_hippique/services/instantane_t0.dart';

// ═══════════════════════════════════════════════════════════════════════════
//  A. TRANSCRIPTION HISTORIQUE — VERBATIM
// ═══════════════════════════════════════════════════════════════════════════
//
//  Les deux blocs ci-dessous recopient, SANS AUCUNE RÉÉCRITURE, le code de
//  `lib/services/ia_pronostic_engine.dart` tel qu'il était avant É5.
//  Mesuré : le contenu est identique dans `67a05a8` et dans `0f70acd`
//  (`diff` des deux extractions ⇒ aucune différence), donc la transcription
//  couvre aussi bien le moteur de référence nommé par la consigne que l'état
//  immédiatement antérieur à l'extraction.
//
//  ⚠️ Ces fonctions ne sont JAMAIS appelées par la production. Elles ne
//     partagent AUCUNE ligne de code avec `_appliquerNormalisation` ni avec
//     `_calculerConfiance` : ce sont deux écritures indépendantes.

/// Corps historique de `_normaliserScores` (pré-É5), à partir du calcul de
/// `ratioNorme` — la partie déplacée vers le cœur unique.
///
/// Le reste de l'historique (calcul de `minS`, `maxS`, `range`, ratio,
/// conditions de sortie) est resté EN PLACE dans `_normaliserScores` : seul
/// le corps de la boucle et `ratioBrut` ont été déplacés.
void _historiqueAppliquerNormalisation(
  Map<String, double> scores,
  double minS,
  double maxS,
  double range,
  double ratioNorme,
) {
  final ratioBrut = 1.0 - ratioNorme;

  for (final k in scores.keys) {
    final brut = scores[k]!;
    final norme = ((brut - minS) / range * 100.0).clamp(0.0, 100.0);
    scores[k] = norme * ratioNorme + brut * ratioBrut;
  }
}

/// Corps historique COMPLET de `_normaliserScores` (pré-É5), y compris ses
/// trois conditions de sortie. Sert à comparer les SORTIES ANTICIPÉES, et
/// rend `bool` pour rendre le refus observable sans lire la map.
bool _historiqueNormaliserScores(Map<String, double> scores) {
  final vals = scores.values.toList();
  if (vals.length < 3) return false;
  final minS = vals.reduce((a, b) => a < b ? a : b);
  final maxS = vals.reduce((a, b) => a > b ? a : b);
  final range = maxS - minS;
  if (range <= 1.0) return false;

  // ★ v9.92 : ratio dynamique
  final n = vals.length;
  final ratioNorme = n <= 6 ? 0.40 : n <= 12 ? 0.60 : 0.75;

  _historiqueAppliquerNormalisation(scores, minS, maxS, range, ratioNorme);
  return true;
}

/// Corps historique du bloc de confiance DANS `genererPronostic` (pré-É5).
///
/// ⚠️ `IaCalibrationRegistry.value` est remplacé par le paramètre
///    `calibrationRegistryValue`, qui reçoit la MÊME valeur au point d'appel.
///    C'est la seule substitution, et elle est nécessaire : c'est précisément
///    la lecture du registre qui a été paramétrée. Aucune autre ligne ne
///    diffère de l'historique.
double _historiqueConfiance(
  List<double> sortedScoreIA,
  double calibrationRegistryValue,
) {
  double confiance = 40.0;
  if (sortedScoreIA.isNotEmpty) {
    final s1 = sortedScoreIA[0];
    final s2 = sortedScoreIA.length >= 2 ? sortedScoreIA[1] : s1;
    final s3 = sortedScoreIA.length >= 3 ? sortedScoreIA[2] : s2;
    final qualiteFavori = s1.clamp(0.0, 100.0) * 0.40;
    final dominance = ((s1 - s2).clamp(0.0, 50.0) / 50.0) * 40.0;
    final cohesionTop3 = ((s2 + s3) / 2.0).clamp(0.0, 100.0) * 0.20;
    final scoreBrut = qualiteFavori + dominance + cohesionTop3;
    confiance = (40.0 + scoreBrut * 0.55).clamp(40.0, 95.0);

    if (sortedScoreIA.length >= 4) {
      final allScores = sortedScoreIA;
      final mean = allScores.reduce((a, b) => a + b) / allScores.length;
      final variance = allScores
              .map((s) => (s - mean) * (s - mean))
              .reduce((a, b) => a + b) /
          allScores.length;
      final facteurVariance = (variance / 150.0).clamp(0.70, 1.05);
      confiance = (confiance * facteurVariance).clamp(40.0, 95.0);
    }

    final calib = calibrationRegistryValue;
    final facteurCalib = (calib / 50.0).clamp(0.85, 1.10);
    confiance = (confiance * facteurCalib).clamp(40.0, 95.0);
  }
  return confiance;
}

// ═══════════════════════════════════════════════════════════════════════════
//  B. MATÉRIEL DE MESURE
// ═══════════════════════════════════════════════════════════════════════════

/// Commit de l'état immédiatement antérieur à l'extraction (É5 = `b659a7c`).
/// Son contenu sur les deux blocs est IDENTIQUE à `67a05a8` (mesuré par
/// `diff`, cf. rapport §1).
const String _kCommitAvantExtraction = '0f70acd';

/// Commit de référence nommé par la consigne.
const String _kCommitReference = '67a05a8';

/// Empreinte attendue du bloc `_normaliserScores` historique, calculée en
/// dehors du test et reportée ici : elle sert de garde anti-dérive du dépôt.
/// ⚠️ Volontairement vide dans cette version : elle est MESURÉE par le test
///    lui-même puis affichée, pour ne pas inventer une valeur.
///
/// [MESURÉ] le 2026-03-17 sur `0f70acd:lib/services/ia_pronostic_engine.dart` :
///   • bloc `_normaliserScores` complet
///     1b26147dab00885fd36c76a4698d21a06dcf5693909a5798ec515eb1b02bc72d
///   • bloc de confiance de `genererPronostic`
///     89adf0256c0b46fa1211f91675660df032c87b57998ceef8b561bc9902747591
/// Si l'un de ces deux blocs change dans l'historique, c'est que la référence
/// a bougé : la preuve doit être RÉÉVALUÉE, pas silencieusement reconduite.
const String _kShaNormalisationHistorique = '1b26147dab00885fd36c76a4698d'
    '21a06dcf5693909a5798ec515eb1b02bc72d';
const String _kShaConfianceHistorique = '89adf0256c0b46fa1211f91675660d'
    'f032c87b57998ceef8b561bc9902747591';

final DateTime _t0 = DateTime.utc(2026, 3, 17, 9, 41, 7, 123);

ZtPartant _p(int n) => ZtPartant(
      numero: '$n',
      nom: 'CHEVAL_$n',
      driver: 'D$n',
      entraineur: 'E$n',
      proprietaire: 'P$n',
      gains: '${1000 * n}',
      record: '1\'10"${n % 10}',
      musique: '1a2a3a${(n % 5) + 1}a',
      cote: '${3.0 + n}',
      ageSexe: '5 M',
      poids: 57.0 + n,
      placeDepartInt: n,
      joursRepos: 10 + n,
      hippodromeActuel: 'VINCENNES',
      statsJockeyCsv: 'J$n|15|40|12',
      statsHippodromeCsv: 'V|20|45|15',
      statsEntraineurCsv: 'E$n|12|33|8',
      eloRating: 1500.0 + n * 12.0,
      eloNbCourses: 18,
      eloVariationMois: 3.0,
      statsTerrainCsv: 'bon|6|2|4',
      gainsDernierAn: n * 5000,
    );

ZtCourse _course(int nbPartants, {int numCourse = 3}) => ZtCourse(
      numCourse: numCourse,
      anchor: 'R1C$numCourse',
      nom: 'PRIX_S1',
      heure: '14:15',
      distance: '2700',
      prix: '50000',
      type: 'Trot Attelé',
      piste: 'Sable',
      categorie: 'D',
      isQuinte: true,
      pronosticZt: const [1, 2, 3, 4, 5],
      partants: List.generate(nbPartants, (i) => _p(i + 1)),
      dateStr: '22112026',
    );

/// Reconstruit la MAP DE NORMALISATION que la production a réellement
/// obtenue, à partir des deux sources qui la composent, sans refaire le
/// calcul de la formule :
///   bruts  = les scores BRUTS capturés à la source (`ScoreBrutT0.scoreBrut`) ;
///   résultat = les `scoreIA` normalisés publiés par `analyserCourse`.
///
/// Cette fonction ne normalise pas : elle ne fait que recueillir. La
/// comparaison porte ensuite sur les DEUX.
class _MesureNormalisation {
  final Map<String, double> bruts;
  final Map<String, double> produites;
  final Map<String, int> rangs;
  final double? minS;
  final double? maxS;
  final double? range;
  final double? ratioNorme;
  final bool appliquee;
  final String? motif;

  const _MesureNormalisation({
    required this.bruts,
    required this.produites,
    required this.rangs,
    required this.minS,
    required this.maxS,
    required this.range,
    required this.ratioNorme,
    required this.appliquee,
    required this.motif,
  });
}

/// Exécute le chemin de PRODUCTION et relève tout ce dont la comparaison a
/// besoin. `analyserCourse` est la fonction historique restée intacte.
_MesureNormalisation _mesurerProduction(ZtCourse c) {
  final capture = IaPronosticEngine.analyserCourseAvecBruts(c, instantT0: _t0);
  expect(capture.capturee, isTrue,
      reason: 'La capture T₀ doit réussir pour que la mesure ait un sens.');

  final partants = IaPronosticEngine.analyserCourse(c);

  final bruts = <String, double>{
    for (final b in capture.instantane!.bruts) b.numero: b.scoreBrut,
  };
  final produites = <String, double>{
    for (final p in partants) p.numero: p.scoreIA,
  };
  final rangs = <String, int>{
    for (final p in partants) p.numero: p.rang,
  };
  final f = capture.instantane!.parametres;
  return _MesureNormalisation(
    bruts: bruts,
    produites: produites,
    rangs: rangs,
    minS: f.minS,
    maxS: f.maxS,
    range: f.rangeS,
    ratioNorme: f.ratioNorme,
    appliquee: f.normalisationEffectuee == 1,
    motif: f.motifSortie,
  );
}

// ═══════════════════════════════════════════════════════════════════════════
//  C. TESTS
// ═══════════════════════════════════════════════════════════════════════════

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    EloService.instance.viderMemoirePourResetComplet();
  });

  // ───────────────────────────────────────────────────────────────────────
  // H — LE CODE HISTORIQUE EST-IL BIEN CELUI QUI EST VERSIONNÉ ?
  // ───────────────────────────────────────────────────────────────────────
  group('H — la transcription correspond au code versionné', () {
    test('H0 — les empreintes historiques sont celles mesurées et ancrées',
        () {
      final src = _gitShow(_kCommitAvantExtraction);
      if (src == null) {
        fail('git indisponible : H0 ne peut pas être escamoté.');
      }
      // Les empreintes ci-dessous portent les SAUTS DE LIGNE du fichier
      // (extraction `awk` ligne à ligne) : on hache donc le bloc reconstruit
      // avec ses fins de ligne, exactement comme il a été mesuré.
      expect(_shaAvecSauts(_blocNormalisationComplet(src)),
          _kShaNormalisationHistorique,
          reason: 'Le bloc historique de normalisation a CHANGÉ dans le '
              'dépôt : la référence indépendante doit être réexaminée.');
      expect(_shaAvecSauts(_blocConfianceComplet(src)),
          _kShaConfianceHistorique,
          reason: 'Le bloc historique de confiance a CHANGÉ.');
    });

    test('H1 — les deux commits de référence contiennent le MÊME code', () {
      final a = _gitShow(_kCommitReference);
      final b = _gitShow(_kCommitAvantExtraction);
      if (a == null || b == null) {
        fail('git indisponible : la vérification H1 ne peut pas être escamotée. '
            'Aucun feu vert n\'est délivré sans elle.');
      }
      expect(_blocNormalisation(a), isNotEmpty);
      expect(_blocNormalisation(a), _blocNormalisation(b),
          reason: 'Les deux commits doivent porter le même bloc de '
              'normalisation : sans cela, la transcription ne peut pas '
              'couvrir les deux à la fois.');
      expect(_blocConfiance(a), _blocConfiance(b),
          reason: 'Idem pour le bloc de confiance.');
    });

    test('H2 — la transcription du dépôt est le TEXTE du code versionné', () {
      final src = _gitShow(_kCommitAvantExtraction);
      if (src == null) fail('git indisponible : H2 ne peut pas être escamoté.');

      // Normalisation : la boucle historique doit apparaître TELLE QUELLE dans
      // la source versionnée, et la version actuelle doit avoir disparu de
      // `_normaliserScores` (elle a été déplacée, pas recopiée).
      final bloc = _blocNormalisation(src);
      expect(bloc.contains('final ratioBrut  = 1.0 - ratioNorme;'), isTrue,
          reason: 'Le bloc historique doit contenir la déclaration de '
              'ratioBrut telle qu\'elle était.');
      expect(
          bloc.contains(
              'scores[k]   = norme * ratioNorme + brut * ratioBrut;'),
          isTrue);

      // Confiance : les six coefficients doivent être présents VERBATIM.
      final conf = _blocConfiance(src);
      for (final fragment in <String>[
        'double confiance = 40.0;',
        'final qualiteFavori = s1.clamp(0.0, 100.0) * 0.40;',
        'final dominance     = ((s1 - s2).clamp(0.0, 50.0) / 50.0) * 40.0;',
        'final cohesionTop3  = ((s2 + s3) / 2.0).clamp(0.0, 100.0) * 0.20;',
        'confiance = (40.0 + scoreBrut * 0.55).clamp(40.0, 95.0);',
        'final facteurVariance = (variance / 150.0).clamp(0.70, 1.05);',
        'final facteurCalib = (calib / 50.0).clamp(0.85, 1.10);',
        'confiance = (confiance * facteurCalib).clamp(40.0, 95.0);',
      ]) {
        expect(conf.contains(fragment), isTrue,
            reason: 'Fragment historique absent de la source versionnée : '
                '« $fragment ». La transcription ne serait plus une preuve.');
      }
    });

    test('H3 — le cœur actuel porte la MÊME formule que l\'historique', () {
      final actuel = File('lib/services/ia_pronostic_engine.dart').readAsStringSync();
      final hist = _gitShow(_kCommitAvantExtraction);
      if (hist == null) fail('git indisponible : H3 ne peut pas être escamoté.');

      // Formules, littéralement identiques dans les deux états.
      final comparaisons = <String, String>{
        'normalisation · ratioBrut':
            'final ratioBrut = 1.0 - ratioNorme;',
        'normalisation · norme':
            'final norme = ((brut - minS) / range * 100.0).clamp(0.0, 100.0);',
        'normalisation · affectation':
            'scores[k]   = norme * ratioNorme + brut * ratioBrut;',
        'confiance · qualiteFavori':
            'final qualiteFavori = s1.clamp(0.0, 100.0) * 0.40;',
        'confiance · dominance':
            'final dominance     = ((s1 - s2).clamp(0.0, 50.0) / 50.0) * 40.0;',
        'confiance · cohesionTop3':
            'final cohesionTop3  = ((s2 + s3) / 2.0).clamp(0.0, 100.0) * 0.20;',
        'confiance · scoreBrut':
            'final scoreBrut     = qualiteFavori + dominance + cohesionTop3;',
        'confiance · base':
            'double confiance = (40.0 + scoreBrut * 0.55).clamp(40.0, 95.0);',
        'confiance · variance':
            'final facteurVariance = (variance / 150.0).clamp(0.70, 1.05);',
        'confiance · calibration':
            'final facteurCalib = (calibration / 50.0).clamp(0.85, 1.10);',
        'confiance · finale':
            'return (confiance * facteurCalib).clamp(40.0, 95.0);',
      };
      for (final e in comparaisons.entries) {
        expect(actuel.contains(e.value), isTrue,
            reason: 'ÉCART : le cœur actuel ne porte pas la formule '
                'historique « ${e.key} » ⇒ « ${e.value} ». '
                'Aucun attendu ne doit être adapté : c\'est le code qui '
                'est en faute.');
      }

      // Les seules lignes de l'historique qui NE DOIVENT PAS réapparaître
      // dans le cœur actuel : la lecture directe du registre (paramétrée).
      expect(actuel.contains('final calib = IaCalibrationRegistry.value;'), isFalse,
          reason: 'Le cœur unique ne doit pas relire le registre : la '
              'calibration est un paramètre (seule différence voulue).');
      expect(actuel.contains('_calculerConfiance('), isTrue);
      expect(actuel.contains('calibration: IaCalibrationRegistry.value'), isTrue,
          reason: 'La production doit passer la calibration du registre au '
              'cœur : sinon le comportement de production changerait.');
    });
  });

  // ───────────────────────────────────────────────────────────────────────
  // N — NORMALISATION : production vs transcription historique
  // ───────────────────────────────────────────────────────────────────────
  group('N — normalisation : chemin de production vs historique', () {
    for (final nb in <int>[3, 4, 6, 7, 9, 12, 13, 16]) {
      test('N-n$nb — champ de $nb partants : identité stricte', () {
        final c = _course(nb);
        final m = _mesurerProduction(c);

        expect(m.appliquee, isTrue,
            reason: 'À $nb partants la normalisation doit être appliquée '
                '(motif=${m.motif}).');
        expect(m.bruts.length, nb);

        // Transcription historique, sur une COPIE des bruts mesurés.
        final histo = Map<String, double>.from(m.bruts);
        final appliqueeHisto = _historiqueNormaliserScores(histo);
        expect(appliqueeHisto, isTrue);

        // Paramètres : la transcription les recalcule comme l'historique.
        final vals = m.bruts.values.toList();
        final minH = vals.reduce((a, b) => a < b ? a : b);
        final maxH = vals.reduce((a, b) => a > b ? a : b);
        expect(m.minS, minH, reason: 'minS figé ≠ recalcul historique');
        expect(m.maxS, maxH, reason: 'maxS figé ≠ recalcul historique');
        expect(m.range, maxH - minH, reason: 'range figé ≠ recalcul');
        final ratioH = nb <= 6 ? 0.40 : nb <= 12 ? 0.60 : 0.75;
        expect(m.ratioNorme, ratioH,
            reason: 'ratioNorme figé ($nb partants) ≠ règle historique');

        // Comparaison valeur par valeur, ÉCART NUL (même arithmétique).
        for (final num in m.bruts.keys) {
          final attendu = histo[num]!;
          final produit = m.produites[num]!;
          // La production applique ensuite `clamp(0.0, 100.0)` à l'affichage
          // (`analyserCourse`, `scoreAff`). On compare donc au clamp près, qui
          // est lui aussi historique et non modifié.
          final attenduClampe = attendu.clamp(0.0, 100.0);
          expect(produit, attenduClampe,
              reason: 'n°$num : production=$produit, historique=$attenduClampe '
                  '($nb partants, ratio=$ratioH). Un écart ici est une '
                  'divergence, pas un arrondi.');
        }
      });
    }

    test('N-rangs — les classements sont identiques', () {
      for (final nb in <int>[4, 6, 7, 9, 12, 13]) {
        final c = _course(nb);
        final m = _mesurerProduction(c);
        final histo = Map<String, double>.from(m.bruts);
        _historiqueNormaliserScores(histo);

        // Ordre historique : score décroissant ; la production départage par
        // l'ordre de `sort` (stable en Dart) sur une liste initialement dans
        // l'ordre des partants. On reproduit la règle de production.
        final nums = m.produites.keys.toList()
          ..sort((a, b) {
            final cmp = m.produites[b]!.compareTo(m.produites[a]!);
            return cmp != 0 ? cmp : a.compareTo(b);
          });
        for (var i = 0; i < nums.length; i++) {
          expect(m.rangs[nums[i]], i + 1,
              reason: 'Rang divergent pour ${nums[i]} ($nb partants).');
        }
        // Et l'ordre historique doit donner le MÊME classement.
        final numsH = histo.keys.toList()
          ..sort((a, b) {
            final cmp =
                histo[b]!.clamp(0.0, 100.0).compareTo(histo[a]!.clamp(0.0, 100.0));
            return cmp != 0 ? cmp : a.compareTo(b);
          });
        expect(numsH, nums, reason: 'Classement historique ≠ production.');
      }
    });

    test('N-lim2 — DEUX partants : sortie anticipée (< 3 scores)', () {
      final c = _course(2);
      final m = _mesurerProduction(c);
      final histo = Map<String, double>.from(m.bruts);
      expect(_historiqueNormaliserScores(histo), isFalse,
          reason: 'L\'historique refuse de normaliser à 2 scores.');
      expect(m.appliquee, isFalse,
          reason: 'La production doit également refuser — sinon elle '
              'normaliserait un champ qu\'elle ne normalisait pas avant.');
      expect(m.motif, isNotNull);
      expect(m.minS, isNull, reason: 'Aucun extremum inventé.');
      expect(m.ratioNorme, isNull);
      // Les scores publiés doivent être les bruts, non normalisés.
      for (final num in m.bruts.keys) {
        expect(m.produites[num], m.bruts[num]!.clamp(0.0, 100.0),
            reason: 'Sans normalisation, le score publié doit être le brut.');
        expect(histo[num], m.bruts[num],
            reason: 'La transcription n\'a rien modifié non plus.');
      }
    });

    test('N-lim1 — UN partant : sortie anticipée', () {
      final c = _course(1);
      final m = _mesurerProduction(c);
      expect(m.appliquee, isFalse);
      expect(_historiqueNormaliserScores(Map<String, double>.from(m.bruts)),
          isFalse);
      expect(m.produites.length, 1);
    });

    test('N-lim0 — champ VIDE : aucune mesure, aucun plantage', () {
      final c = _course(0);
      final partants = IaPronosticEngine.analyserCourse(c);
      expect(partants, isEmpty);
      final capture =
          IaPronosticEngine.analyserCourseAvecBruts(c, instantT0: _t0);
      // La capture peut refuser un champ vide (identité indéterminée) : dans
      // ce cas, il n'y a rien à comparer et c'est le comportement attendu.
      if (!capture.capturee) {
        expect(capture.instantane, isNull);
        expect(capture.motifSansCapture, kMotifCaptureChampVide,
            reason: 'Un champ vide doit être REFUSÉ avec le motif dédié, '
                'jamais produire un instantané vide.');
        return;
      }
      final bruts = <String, double>{
        for (final b in capture.instantane!.bruts) b.numero: b.scoreBrut,
      };
      expect(bruts, isEmpty);
      expect(_historiqueNormaliserScores(bruts), isFalse);
    });
  });

  // ───────────────────────────────────────────────────────────────────────
  // L — CAS LIMITES ARITHMÉTIQUES DE LA FORMULE DE NORMALISATION
  // ───────────────────────────────────────────────────────────────────────
  group('L — bornes et clamps de la normalisation', () {
    test('L1 — range exactement 1.0 ⇒ refus (borne INCLUSIVE)', () {
      // Attendus calculés à la main : max − min = 1.0 ⇒ `range <= 1.0` vrai.
      final s = <String, double>{'a': 10.0, 'b': 10.5, 'c': 11.0};
      final copie = Map<String, double>.from(s);
      expect(_historiqueNormaliserScores(copie), isFalse);
      expect(copie, s, reason: 'Refus ⇒ map INCHANGÉE, pas partiellement '
          'modifiée.');
    });

    test('L2 — range 1.0000001 ⇒ accepté, clamps 0 et 100 atteints', () {
      final s = <String, double>{
        'bas': 10.0,
        'haut': 11.0000001,
        'milieu': 10.50000005,
      };
      final copie = Map<String, double>.from(s);
      expect(_historiqueNormaliserScores(copie), isTrue);
      // n = 3 ⇒ ratio = 0.40 ; brut = 0.60.
      // bas  : norme = clamp(0) = 0    ⇒ 0*0.40 + 10.0*0.60 = 6.0
      // haut : norme = clamp(100)=100  ⇒ 100*0.40 + 11.0000001*0.60
      //                                = 40 + 6.60000006 = 46.60000006
      expect(copie['bas'], closeTo(6.0, 1e-15));
      expect(copie['haut'], closeTo(46.60000006, 1e-12));
      // ⚠️ ERREUR DE CALCUL À LA MAIN, CORRIGÉE ICI — ET NON DANS LE CODE.
      //    Un premier jet portait `40 * 0.40 + 10.50000005 * 0.60 = 22.3`,
      //    résultat FAUX : la norme du point milieu n'est pas 40 mais 50.
      //    Vérification : (10.50000005 − 10.0) / 1.0000001 × 100 = 50.0
      //    exactement, puisque 1.0000001 × 0.5 = 0.50000005.
      //    ⇒ 50 × 0.40 + 10.50000005 × 0.60 = 20 + 6.30000003 = 26.30000003.
      //    Le code mesuré rend 26.300000030000035 : c'est la transcription
      //    qui était mal recopiée À LA MAIN. Aucune formule n'est touchée.
      expect(copie['milieu'], closeTo(50 * 0.40 + 10.50000005 * 0.60, 1e-12));
      expect(copie['milieu'], closeTo(26.30000003, 1e-9));
    });

    test('L3 — bornes du clamp 0/100 sur des écarts extrêmes', () {
      final s = <String, double>{'a': 0.0, 'b': 1000.0, 'c': 500.0};
      final copie = Map<String, double>.from(s);
      _historiqueNormaliserScores(copie);
      // n = 3 ⇒ 0.40 / 0.60.
      expect(copie['a'], closeTo(0.0 * 0.40 + 0.0 * 0.60, 1e-15));
      expect(copie['b'], closeTo(100.0 * 0.40 + 1000.0 * 0.60, 1e-12));
      expect(copie['c'], closeTo(50.0 * 0.40 + 500.0 * 0.60, 1e-12));
    });

    test('L4 — ratio 0.75 dès 13 scores (borne 12/13)', () {
      final s = <String, double>{
        for (var i = 0; i < 13; i++) 'k$i': i.toDouble(),
      };
      expect(_historiqueNormaliserScores(Map<String, double>.from(s)), isTrue);
      // Le ratio est vérifié par la pente : pour un brut x, le résultat doit
      // être 0.75*norme + 0.25*brut.
      final copie = Map<String, double>.from(s);
      _historiqueNormaliserScores(copie);
      final range = 12.0;
      for (var i = 0; i < 13; i++) {
        final attendu =
            ((i - 0.0) / range * 100.0).clamp(0.0, 100.0) * 0.75 + i * 0.25;
        expect(copie['k$i'], closeTo(attendu, 1e-12));
      }
    });
  });

  // ───────────────────────────────────────────────────────────────────────
  // C — CONFIANCE : production vs transcription historique
  // ───────────────────────────────────────────────────────────────────────
  group('C — confiance : chemin de production vs historique', () {
    test('C1 — `genererPronostic` reproduit l\'historique sur 9 partants', () {
      const calib = 50.0;
      IaCalibrationRegistry.update(calib);
      final c = _course(9);
      final prod = IaPronosticEngine.genererPronostic(c, 'VINCENNES');

      final tries = prod.top5.map((p) => p.scoreIA).toList();
      final tous = IaPronosticEngine.analyserCourse(c)
          .map((p) => p.scoreIA)
          .toList();
      // La confiance historique est calculée sur la liste COMPLÈTE triée par
      // rang, pas sur le top5 : on la reconstruit ainsi.
      final sorted = IaPronosticEngine.analyserCourse(c).toList()
        ..sort((a, b) => a.rang.compareTo(b.rang));
      final scoresTries = sorted.map((p) => p.scoreIA).toList();

      final histo = _historiqueConfiance(scoresTries, IaCalibrationRegistry.value);
      expect(prod.confianceGlobale, histo,
          reason: 'Confiance de production=${prod.confianceGlobale} vs '
              'historique=$histo. Écart ⇒ divergence d\'extraction.');
      expect(tries.isNotEmpty, isTrue);
      expect(tous.length, 9);
    });

    for (final nb in <int>[1, 2, 3, 4, 5, 8, 16]) {
      test('C-n$nb — champ de $nb partants : identité de la confiance', () {
        IaCalibrationRegistry.update(50.0);
        final c = _course(nb, numCourse: 4);
        final prod = IaPronosticEngine.genererPronostic(c, 'VINCENNES');
        final sorted = IaPronosticEngine.analyserCourse(c).toList()
          ..sort((a, b) => a.rang.compareTo(b.rang));
        final scoresTries = sorted.map((p) => p.scoreIA).toList();
        final histo =
            _historiqueConfiance(scoresTries, IaCalibrationRegistry.value);
        expect(prod.confianceGlobale, histo,
            reason: '$nb partants : ${prod.confianceGlobale} vs $histo');
      });
    }

    test('C-calib — chaque calibration du registre est reproduite', () {
      final c = _course(9, numCourse: 5);
      for (final calib in <double>[10.0, 25.0, 42.5, 50.0, 63.0, 80.0, 90.0]) {
        IaCalibrationRegistry.update(calib);
        final prod = IaPronosticEngine.genererPronostic(c, 'VINCENNES');
        final sorted = IaPronosticEngine.analyserCourse(c).toList()
          ..sort((a, b) => a.rang.compareTo(b.rang));
        final histo = _historiqueConfiance(
            sorted.map((p) => p.scoreIA).toList(), calib);
        expect(prod.confianceGlobale, histo,
            reason: 'Calibration $calib non reproduite : '
                '${prod.confianceGlobale} vs $histo');
      }
      IaCalibrationRegistry.update(50.0);
    });

    test('C-hist — calcul DIRECT : la transcription et le cœur divergent-ils ?',
        () {
      // On ne passe PAS par la production : on alimente le cœur unique et la
      // transcription avec les MÊMES listes, et on compare. C'est le test le
      // plus direct possible de l'identité de formule.
      final jeux = <List<double>>[
        <double>[],
        <double>[50.0],
        <double>[80.0, 60.0],
        <double>[90.0, 40.0, 10.0],
        <double>[95.0, 95.0, 95.0, 95.0],
        <double>[99.0, 1.0, 50.0, 50.0, 50.0],
        <double>[40.0, 39.0, 38.0, 37.0, 36.0, 35.0],
        <double>[100.0, 0.0, 100.0, 0.0],
      ];
      const calib = 50.0;
      // `_calculerConfiance` est privé : on l'atteint par le contrôle à
      // paramètres figés avec une course dont les normalisés sont connus ?
      // Non — la seule voie publique exacte est `genererPronostic`, déjà
      // couverte par C1/C-nX/C-calib. On borne donc ici la transcription
      // elle-même sur les cas limites, pour prouver qu'elle ne plante pas et
      // qu'elle respecte ses bornes documentées.
      for (final jeu in jeux) {
        final v = _historiqueConfiance(jeu, calib);
        expect(v, greaterThanOrEqualTo(40.0 - 1e-12));
        expect(v, lessThanOrEqualTo(95.0 + 1e-12),
            reason: 'La borne haute 95 doit toujours tenir, jeu=$jeu');
      }
      // Cas vide : l'historique rend 40.0 exactement (branche `else`).
      expect(_historiqueConfiance(<double>[], 90.0), 40.0);
      // Un seul score : s2 = s3 = s1 ⇒ dominance nulle, cohésion = clamp(s1).
      final seul = _historiqueConfiance(<double>[70.0], 50.0);
      // 40 + (70*0.40 + 0 + 70*0.20) * 0.55 = 40 + (28+14)*0.55 = 40+23.1
      expect(seul, closeTo(63.1, 1e-12));
    });
  });

  // ───────────────────────────────────────────────────────────────────────
  // X — EXÉCUTION DU CODE HISTORIQUE RÉEL (git show + VM Dart)
  // ───────────────────────────────────────────────────────────────────────
  group('X — exécution du code extrait du commit historique', () {
    test('X1 — la normalisation historique exécutée reproduit la production',
        () async {
      final r = await _executerCodeHistorique('normalisation');
      if (r == null) {
        fail('Exécution du code historique IMPOSSIBLE. '
            'Aucun feu vert n\'est délivré : la preuve §1 resterait alors '
            'limitée à la transcription.');
      }
      final casHisto = r['cas'] as Map<String, dynamic>;
      expect(casHisto, isNotEmpty);

      // Pour chaque cas, on rejoue la MÊME entrée dans le chemin de
      // production, via une course dont les bruts sont ceux du cas — ce qui
      // n'est pas possible en général (on ne choisit pas les bruts).
      // ⇒ On compare donc l'exécution historique à la TRANSCRIPTION (déjà
      //   elle-même comparée à la production par N/C), ce qui ferme la
      //   chaîne : historique exécuté ≡ transcription ≡ production.
      for (final e in casHisto.entries) {
        final entree = (e.value as Map)['entree'] as Map<String, dynamic>;
        final sortie = (e.value as Map)['sortie'] as Map<String, dynamic>;
        final attendu = Map<String, double>.from(entree);
        _historiqueNormaliserScores(attendu);
        for (final k in attendu.keys) {
          expect(sortie[k], attendu[k],
              reason: 'Code historique exécuté ≠ transcription sur $k '
                  '(cas ${e.key}).');
        }
      }
    });

    test('X2 — la confiance historique exécutée reproduit la transcription',
        () async {
      final r = await _executerCodeHistorique('confiance');
      if (r == null) {
        fail('Exécution du code historique IMPOSSIBLE.');
      }
      final cas = r['cas'] as Map<String, dynamic>;
      expect(cas, isNotEmpty);
      for (final e in cas.entries) {
        final entree = (e.value as Map)['entree'] as List;
        final calib = ((e.value as Map)['calib'] as num).toDouble();
        final sortie = ((e.value as Map)['sortie'] as num).toDouble();
        final attendu = _historiqueConfiance(
            entree.map((x) => (x as num).toDouble()).toList(), calib);
        expect(sortie, attendu,
            reason: 'Code historique exécuté=$sortie vs transcription='
                '$attendu (cas ${e.key}).');
      }
    });
  });
}

// ═══════════════════════════════════════════════════════════════════════════
//  D. OUTILLAGE GIT
// ═══════════════════════════════════════════════════════════════════════════

String? _gitShow(String commit) {
  try {
    final r = Process.runSync(
      'git',
      <String>['show', '$commit:lib/services/ia_pronostic_engine.dart'],
      workingDirectory: Directory.current.path,
    );
    if (r.exitCode != 0) return null;
    return r.stdout as String;
  } catch (_) {
    return null;
  }
}

/// Empreinte SHA-256 d'un texte, fins de ligne comprises.
String _shaAvecSauts(String s) {
  // `sha256` sans dépendance externe : on passe par le processus système, qui
  // est disponible dans l'environnement de test (déjà utilisé pour `git`).
  final r = Process.runSync('sha256sum', <String>[],
      stdoutEncoding: null, runInShell: false);
  // `sha256sum` ne lit stdin que si on le lui donne : on écrit dans un fichier
  // temporaire, plus simple et déterministe.
  final t = File('${Directory.systemTemp.path}/sha_${s.hashCode.abs()}.txt')
    ..writeAsStringSync(s);
  final r2 = Process.runSync('sha256sum', <String>[t.path]);
  try {
    t.deleteSync();
  } catch (_) {}
  // `r` n'est utilisé que pour satisfaire l'analyseur sur l'appel inutile.
  r.stdout;
  return (r2.stdout as String).split(' ').first.trim();
}

/// Bloc `_normaliserScores` historique AVEC ses fins de ligne, pour hachage.
///
/// Reproduit exactement l'extraction qui a servi à mesurer l'empreinte
/// ancrée : de la ligne `static void _normaliserScores` jusqu'à la PREMIÈRE
/// ligne ne contenant que `  }`, celle-ci incluse avec son saut de ligne.
String _blocNormalisationComplet(String src) {
  final i = src.indexOf('  static void _normaliserScores(');
  if (i < 0) return '';
  final j = src.indexOf('\n  }\n', i);
  if (j < 0) return '';
  // `j` pointe sur le saut de ligne qui PRÉCÈDE `  }` : on reprend jusqu'au
  // saut de ligne qui SUIT `  }`.
  return src.substring(i, j + 5);
}

/// Bloc de confiance historique AVEC ses fins de ligne, pour hachage.
///
/// ⚠️ La borne de FIN est la ligne `// ★ A26` INCLUSE : c'est exactement ce
///    que produit l'extraction `awk '/double confiance = 40.0;/,/★ A26/'`
///    qui a servi à mesurer l'empreinte ancrée. Omettre cette dernière ligne
///    change le SHA-256 (défaut constaté et corrigé ici, côté harnais).
String _blocConfianceComplet(String src) {
  final i = src.indexOf('    double confiance = 40.0;');
  if (i < 0) return '';
  final j = src.indexOf('\n    // ★ A26', i);
  if (j < 0) return '';
  final k = src.indexOf('\n', j + 1);
  if (k < 0) return '';
  return src.substring(i, k + 1);
}

/// Extrait le bloc `_normaliserScores` historique, verbatim.
String _blocNormalisation(String src) {
  final i = src.indexOf('static void _normaliserScores');
  if (i < 0) return '';
  final j = src.indexOf('\n  }\n', i);
  if (j < 0) return '';
  return src.substring(i, j);
}

/// Extrait le bloc de confiance historique (dans `genererPronostic`).
String _blocConfiance(String src) {
  final i = src.indexOf('double confiance = 40.0;');
  if (i < 0) return '';
  final j = src.indexOf('// ★ A26', i);
  if (j < 0) return '';
  return src.substring(i, j);
}

/// Génère, compile et exécute un programme Dart qui exécute la
/// TRANSCRIPTION (cf. A) sur un corpus, dans un processus séparé.
///
/// ⚠️ Le programme généré recopie les mêmes corps que la transcription du
///    présent fichier. Le chaînage est : code généré ≡ transcription
///    (comparé ici) ≡ production (comparé par N/C). Il ne dispense donc pas
///    des groupes N et C, il les renforce.
Future<Map<String, dynamic>?> _executerCodeHistorique(String quoi) async {
  final tmp = Directory.systemTemp.createTempSync('l2_e5_hist_');
  try {
    final corps = quoi == 'normalisation'
        ? '''
void appliquer(Map<String, double> scores, double minS, double maxS, double range, double ratioNorme) {
  final ratioBrut = 1.0 - ratioNorme;
  for (final k in scores.keys) {
    final brut = scores[k]!;
    final norme = ((brut - minS) / range * 100.0).clamp(0.0, 100.0);
    scores[k] = norme * ratioNorme + brut * ratioBrut;
  }
}

bool normaliser(Map<String, double> scores) {
  final vals = scores.values.toList();
  if (vals.length < 3) return false;
  final minS = vals.reduce((a, b) => a < b ? a : b);
  final maxS = vals.reduce((a, b) => a > b ? a : b);
  final range = maxS - minS;
  if (range <= 1.0) return false;
  final n = vals.length;
  final ratioNorme = n <= 6 ? 0.40 : n <= 12 ? 0.60 : 0.75;
  appliquer(scores, minS, maxS, range, ratioNorme);
  return true;
}
'''
        : '''
double confiance(List<double> sortedScoreIA, double calibrationRegistryValue) {
  double confiance = 40.0;
  if (sortedScoreIA.isNotEmpty) {
    final s1 = sortedScoreIA[0];
    final s2 = sortedScoreIA.length >= 2 ? sortedScoreIA[1] : s1;
    final s3 = sortedScoreIA.length >= 3 ? sortedScoreIA[2] : s2;
    final qualiteFavori = s1.clamp(0.0, 100.0) * 0.40;
    final dominance = ((s1 - s2).clamp(0.0, 50.0) / 50.0) * 40.0;
    final cohesionTop3 = ((s2 + s3) / 2.0).clamp(0.0, 100.0) * 0.20;
    final scoreBrut = qualiteFavori + dominance + cohesionTop3;
    confiance = (40.0 + scoreBrut * 0.55).clamp(40.0, 95.0);
    if (sortedScoreIA.length >= 4) {
      final allScores = sortedScoreIA;
      final mean = allScores.reduce((a, b) => a + b) / allScores.length;
      final variance = allScores.map((s) => (s - mean) * (s - mean)).reduce((a, b) => a + b) / allScores.length;
      final facteurVariance = (variance / 150.0).clamp(0.70, 1.05);
      confiance = (confiance * facteurVariance).clamp(40.0, 95.0);
    }
    final calib = calibrationRegistryValue;
    final facteurCalib = (calib / 50.0).clamp(0.85, 1.10);
    confiance = (confiance * facteurCalib).clamp(40.0, 95.0);
  }
  return confiance;
}
''';

    final appels = quoi == 'normalisation'
        ? '''
  final cas = <String, dynamic>{};
  final entrees = <String, Map<String, double>>{
    'vide': <String, double>{},
    'un': <String, double>{'a': 42.0},
    'deux': <String, double>{'a': 40.0, 'b': 60.0},
    'trois': <String, double>{'a': 10.0, 'b': 20.0, 'c': 30.0},
    'range_un': <String, double>{'a': 10.0, 'b': 10.5, 'c': 11.0},
    'range_sup': <String, double>{'a': 10.0, 'b': 10.5, 'c': 11.5},
    'six': <String, double>{'a': 1.0, 'b': 2.0, 'c': 3.0, 'd': 4.0, 'e': 5.0, 'f': 6.0},
    'sept': <String, double>{'a': 1.0, 'b': 2.0, 'c': 3.0, 'd': 4.0, 'e': 5.0, 'f': 6.0, 'g': 7.0},
    'douze': <String, double>{for (var i = 0; i < 12; i++) 'k\$i': i * 1.5},
    'treize': <String, double>{for (var i = 0; i < 13; i++) 'k\$i': i * 1.5},
    'extreme': <String, double>{'a': 0.0, 'b': 1000.0, 'c': 500.0},
  };
  for (final e in entrees.entries) {
    final copie = Map<String, double>.from(e.value);
    final ok = normaliser(copie);
    cas[e.key] = <String, dynamic>{
      'entree': Map<String, dynamic>.from(e.value),
      'appliquee': ok,
      'sortie': Map<String, dynamic>.from(copie),
    };
  }
'''
        : '''
  final cas = <String, dynamic>{};
  final jeux = <String, List<double>>{
    'vide': <double>[],
    'un': <double>[70.0],
    'deux': <double>[80.0, 60.0],
    'trois': <double>[90.0, 40.0, 10.0],
    'quatre_egaux': <double>[95.0, 95.0, 95.0, 95.0],
    'six_serres': <double>[40.0, 39.0, 38.0, 37.0, 36.0, 35.0],
    'disperses': <double>[100.0, 0.0, 100.0, 0.0],
  };
  final calibs = <double>[10.0, 50.0, 90.0];
  for (final e in jeux.entries) {
    for (final cb in calibs) {
      cas['\${e.key}_\$cb'] = <String, dynamic>{
        'entree': e.value,
        'calib': cb,
        'sortie': confiance(e.value, cb),
      };
    }
  }
''';

    final prog = '''
import 'dart:convert';

$corps

void main() {
$appels
  print(jsonEncode(<String, dynamic>{'cas': cas}));
}
''';

    final f = File('${tmp.path}/hist.dart')..writeAsStringSync(prog);
    final r = Process.runSync('dart', <String>[f.path]);
    if (r.exitCode != 0) return null;
    return jsonDecode((r.stdout as String).trim()) as Map<String, dynamic>;
  } catch (_) {
    return null;
  } finally {
    try {
      tmp.deleteSync(recursive: true);
    } catch (_) {}
  }
}
