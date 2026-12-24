// ═══════════════════════════════════════════════════════════════════════════
//  TG103 — MOTEUR : appartenance au galop des critères P (poids porté) et
//          H (score de vitesse par la distance de spécialité)
//
//  MANDAT 24/12 — BLOC 1, famille « catégorie silencieusement exclue ».
//  Complément « Calcul du poids porté et seuil de vitesse ».
//
//  ── CE QUI ÉTAIT FAUX (MESURÉ SUR `git show c1682a6` DEUX FOIS) ─────────
//
//  Deux sites de `ia_pronostic_engine.dart` portaient, en DEUX COPIES
//  INDÉPENDANTES, la même liste écrite à la main :
//
//      final isGalopCourse = course.type.toLowerCase().contains('plat') ||
//                            course.type.toLowerCase().contains('haie') ||
//                            course.type.toLowerCase().contains('steeple');
//
//  La classification métier fixée par la consigne est :
//      Galop    = Plat ∪ Obstacle
//      Obstacle = Haies ∪ Steeple-chase ∪ Cross
//
//  Or `ZoneTurfService._pmuDisciplineToZt` (zone_turf_service.dart:3227)
//  produit SIX libellés et JAMAIS le mot « obstacle » :
//      'Plat', 'Haies', 'Steeple Chase', 'Attelé', 'Monté', 'Cross'
//
//  → « Cross » n'était reconnu par AUCUNE branche : une course de cross
//    recevait `scorePoids = 50.0` (neutralité réservée au TROT) et le seuil
//    de vitesse du TROT (8,5) au lieu de celui du galop (13,0).
//
//  C'est une erreur de RECONNAISSANCE DE DISCIPLINE, pas une question de
//  pertinence mathématique.
//
//  ── CE QUE CE TÉMOIN MESURE ──────────────────────────────────────────────
//
//   T1  Le prédicat unique reconnaît les 6 libellés du producteur, selon la
//       classification métier (4 vrais / 2 faux) + robustesse.
//   T2  La formule `scorePoids` (barème 85/73/62/50/38/27/15) est INCHANGÉE
//       et rend les mêmes valeurs qu'avant.
//   T3  Sur les 4 disciplines de galop, `ScoresCriteres.poidsRel` vaut
//       DÉSORMAIS la valeur du barème (73.00 ici) — y compris « Cross ».
//       Sur les 2 disciplines de trot, elle vaut TOUJOURS 50.00 (neutralité).
//   T4  Le seuil de vitesse (13,0 galop / 8,5 trot) est INCHANGÉ : « Cross »
//       bascule du seuil trot au seuil galop, ce qui change le score H
//       mesurablement sur un record qui tombe entre les deux seuils.
//   T5  CONTRE-ÉPREUVE de l'ancien comportement : le prédicat écrit à la
//       main reproduit le comportement d'avant et DIVERGE sur « Cross ».
//       L'écart chiffré est le gain de la correction.
//   T6  Garde structurelle : l'ancienne liste n'existe plus dans `lib/`.
//
//  AUCUNE FORMULE, AUCUN POIDS, AUCUN SEUIL N'EST MODIFIÉ.
// ═══════════════════════════════════════════════════════════════════════════
library;

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:pronostic_hippique/models/zt_models.dart';
import 'package:pronostic_hippique/services/elo_service.dart';
import 'package:pronostic_hippique/services/ia_memory_models.dart';
import 'package:pronostic_hippique/services/ia_memory_service.dart';
import 'package:pronostic_hippique/services/ia_pronostic_engine.dart';
import 'package:pronostic_hippique/utils/discipline_utils.dart';

// ── Les 6 libellés RÉELLEMENT produits par `_pmuDisciplineToZt` ──────────
const List<String> _kLibellesProducteur = <String>[
  'Plat',
  'Haies',
  'Steeple Chase',
  'Attelé',
  'Monté',
  'Cross',
];

/// Classification métier : Galop = Plat ∪ Haies ∪ Steeple-chase ∪ Cross.
const Set<String> _kGalop = <String>{'Plat', 'Haies', 'Steeple Chase', 'Cross'};

/// ANCIENNE liste (deux copies dans le moteur avant le 24/12) — reproduite
/// ici comme CONTRE-ÉPREUVE, jamais utilisée par `lib/`.
bool _ancienIsGalop(String type) {
  final String t = type.toLowerCase();
  return t.contains('plat') || t.contains('haie') || t.contains('steeple');
}

ZtPartant _p(int n, {double poids = 0.0, String record = ''}) => ZtPartant(
      numero: '$n',
      nom: 'CHEVAL_$n',
      driver: 'D$n',
      entraineur: 'E$n',
      proprietaire: 'P$n',
      gains: '${1000 * n}',
      record: record,
      musique: '1a2a3a${(n % 5) + 1}a',
      cote: '${3.0 + n}',
      ageSexe: '5 M',
      poids: poids,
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

/// Champ de 4 partants, poids 56 / 58 / 60 / 62 → poids moyen = 59,0.
/// Le partant 1 (56 kg) a donc delta = 59 − 56 = +3,0 → barème 73,0.
ZtCourse _course(String type, {String record = ''}) => ZtCourse(
      numCourse: 3,
      anchor: 'R1C3',
      nom: 'PRIX_TG103',
      heure: '14:15',
      distance: '5000',
      prix: '50000',
      type: type,
      piste: 'Sable',
      categorie: 'D',
      isQuinte: true,
      pronosticZt: const [1, 2, 3, 4],
      partants: List<ZtPartant>.generate(
          4, (int i) => _p(i + 1, poids: 56.0 + 2.0 * i, record: record)),
      dateStr: '22112026',
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    EloService.instance.viderMemoirePourResetComplet();
    await IaMemoryService.init();
  });

  tearDown(() {
    EloService.instance.viderMemoirePourResetComplet();
  });

  // ═══════════════════════════════════════════════════════════════════════
  // T1 — LE PRÉDICAT UNIQUE
  // ═══════════════════════════════════════════════════════════════════════
  test('T1 — estDisciplineGalop reconnaît les 6 libellés du producteur',
      () {
    final List<String> fautifs = <String>[];
    for (final String t in _kLibellesProducteur) {
      final bool attendu = _kGalop.contains(t);
      final bool obtenu = estDisciplineGalop(t);
      if (attendu != obtenu) {
        fautifs.add('$t: attendu=$attendu obtenu=$obtenu');
      }
    }
    // ignore: avoid_print
    print('[TG103-T1] fautifs=$fautifs');
    expect(fautifs, isEmpty,
        reason: 'la classification métier doit être respectée pour les '
            '6 libellés réellement produits');
  });

  test('T1b — robustesse : casse, espaces, null, libellé inconnu', () {
    expect(estDisciplineGalop('CROSS'), isTrue);
    expect(estDisciplineGalop('  cross  '), isTrue);
    expect(estDisciplineGalop('STEEPLE CHASE'), isTrue);
    expect(estDisciplineGalop('attelé'), isFalse);
    expect(estDisciplineGalop(null), isFalse);
    expect(estDisciplineGalop(''), isFalse);
    expect(estDisciplineGalop('   '), isFalse);
    // Fonction TOTALE : un libellé inconnu rend false (neutralité), jamais
    // une devinette ni une exception.
    expect(estDisciplineGalop('Discipline Inexistante'), isFalse);
    // ignore: avoid_print
    print('[TG103-T1b] robustesse OK');
  });

  // ═══════════════════════════════════════════════════════════════════════
  // T2 — LA FORMULE `scorePoids` EST INCHANGÉE
  // ═══════════════════════════════════════════════════════════════════════
  test('T2 — barème scorePoids inchangé (85/73/62/50/38/27/15)', () {
    // poids du partant 1 = 56 kg ; on fait varier le poids moyen du champ
    // pour parcourir le barème par delta = poidsMoyen − 56.
    final ZtPartant p1 = _p(1, poids: 56.0);
    final Map<String, double> attendu = <String, double>{
      'delta +4.0 (moy 60.0)': 85.0,
      'delta +2.5 (moy 58.5)': 73.0,
      'delta +1.0 (moy 57.0)': 62.0,
      'delta  0.0 (moy 56.0)': 50.0,
      'delta -2.0 (moy 54.0)': 38.0,
      'delta -3.5 (moy 52.5)': 27.0,
      'delta -5.0 (moy 51.0)': 15.0,
      'poids 0 (donnée absente)': 50.0,
    };
    final Map<String, double> obtenu = <String, double>{
      'delta +4.0 (moy 60.0)': p1.scorePoids(60.0),
      'delta +2.5 (moy 58.5)': p1.scorePoids(58.5),
      'delta +1.0 (moy 57.0)': p1.scorePoids(57.0),
      'delta  0.0 (moy 56.0)': p1.scorePoids(56.0),
      'delta -2.0 (moy 54.0)': p1.scorePoids(54.0),
      'delta -3.5 (moy 52.5)': p1.scorePoids(52.5),
      'delta -5.0 (moy 51.0)': p1.scorePoids(51.0),
      'poids 0 (donnée absente)': _p(1, poids: 0.0).scorePoids(59.0),
    };
    // ignore: avoid_print
    print('[TG103-T2] obtenu=$obtenu');
    expect(obtenu, equals(attendu));
  });

  // ═══════════════════════════════════════════════════════════════════════
  // T3 — CRITÈRE P (poids porté) PAR LE MOTEUR RÉEL
  // ═══════════════════════════════════════════════════════════════════════
  test('T3 — poidsRel : 73,00 sur les 4 disciplines de galop, 50,00 en trot',
      () {
    final Map<String, double> mesure = <String, double>{};
    for (final String t in _kLibellesProducteur) {
      final (_, Map<String, ScoresCriteres> cr) =
          IaPronosticEngine.analyserCourseAvecCriteres(_course(t));
      mesure[t] = double.parse(cr['1']!.poidsRel.toStringAsFixed(4));
    }
    // ignore: avoid_print
    print('[TG103-T3] poidsRel=$mesure');

    for (final String t in _kLibellesProducteur) {
      if (_kGalop.contains(t)) {
        expect(mesure[t], equals(73.0),
            reason: '$t est du galop → barème (delta +3,0 → 73,0), '
                'et non la neutralité 50,0 réservée au trot');
      } else {
        expect(mesure[t], equals(50.0),
            reason: '$t est du trot → neutralité 50,0 (inchangée)');
      }
    }
  });

  test('T3b — l\'exclusion de Cross était mesurable (contre-épreuve)', () {
    // Ce que l'ANCIENNE liste produisait pour Cross, reproduit ici.
    expect(_ancienIsGalop('Cross'), isFalse,
        reason: 'contre-épreuve : l\'ancienne liste ne reconnaissait pas Cross');
    // Score reçu par une course de Cross AVANT : neutralité 50,0.
    // Score reçu APRÈS : 73,0 (barème).
    final ZtPartant p1 = _p(1, poids: 56.0);
    const double poidsMoyen = 59.0;
    final double avant = _ancienIsGalop('Cross') ? p1.scorePoids(poidsMoyen) : 50.0;
    final double apres =
        estDisciplineGalop('Cross') ? p1.scorePoids(poidsMoyen) : 50.0;
    // ignore: avoid_print
    print('[TG103-T3b] Cross poidsRel avant=${avant.toStringAsFixed(2)} '
        'apres=${apres.toStringAsFixed(2)}');
    expect(avant, equals(50.0));
    expect(apres, equals(73.0));
    expect(apres - avant, equals(23.0));
  });

  // ═══════════════════════════════════════════════════════════════════════
  // T4 — CRITÈRE H (seuil de vitesse) PAR LE MOTEUR RÉEL
  // ═══════════════════════════════════════════════════════════════════════
  test('T4 — seuils de vitesse 13,0 / 8,5 inchangés ; Cross passe au galop',
      () {
    // distance 5000 m, record 384 s → vitesse = 5000/384 = 13,02 m/s
    //   ≥ 13,0 (galop) ET ≥ 8,5 (trot)  → H = scoreForme * 1,15 dans les 2 cas
    // record 455 s → vitesse = 5000/455 = 10,99 m/s
    //   < 13,0 (galop) MAIS ≥ 8,5 (trot) → H diverge : 0,90 en galop, 1,15 en trot
    final Map<String, double> rapide = <String, double>{};
    final Map<String, double> lent = <String, double>{};
    for (final String t in _kLibellesProducteur) {
      final (_, Map<String, ScoresCriteres> r) = IaPronosticEngine
          .analyserCourseAvecCriteres(_course(t, record: '6\'24"'));
      rapide[t] = double.parse(r['1']!.distSpec.toStringAsFixed(4));
      final (_, Map<String, ScoresCriteres> l) = IaPronosticEngine
          .analyserCourseAvecCriteres(_course(t, record: '7\'35"'));
      lent[t] = double.parse(l['1']!.distSpec.toStringAsFixed(4));
    }
    // ignore: avoid_print
    print('[TG103-T4] distSpec rapide(13,02 m/s)=$rapide');
    // ignore: avoid_print
    print('[TG103-T4] distSpec lent(10,99 m/s)=$lent');

    final ZtPartant ref = _p(1, poids: 56.0, record: '6\'24"');
    final double x90 = double.parse((ref.scoreForme * 0.90).toStringAsFixed(4));
    final double x115 = double.parse((ref.scoreForme * 1.15).toStringAsFixed(4));
    // ignore: avoid_print
    print('[TG103-T4] reference scoreForme=${ref.scoreForme.toStringAsFixed(4)} '
        'x0.90=$x90 x1.15=$x115');

    // Vitesse 13,02 : au-dessus des DEUX seuils → x1,15 partout.
    for (final String t in _kLibellesProducteur) {
      expect(rapide[t], equals(x115),
          reason: '$t : 13,02 m/s ≥ 13,0 et ≥ 8,5');
    }

    // Vitesse 10,99 : entre les deux seuils.
    //   Galop (dont Cross) → sous 13,0 → x0,90
    //   Trot               → au-dessus de 8,5 → x1,15
    for (final String t in _kLibellesProducteur) {
      expect(lent[t], equals(_kGalop.contains(t) ? x90 : x115),
          reason: '$t : le seuil dépend de l\'appartenance au galop, '
              'et les valeurs 13,0 / 8,5 sont inchangées');
    }

    // Contre-épreuve chiffrée : ce que Cross recevait AVANT (seuil trot 8,5).
    final double crossAvant = _ancienIsGalop('Cross') ? x90 : x115;
    expect(crossAvant, equals(x115),
        reason: 'avant, Cross était traité comme du trot (seuil 8,5)');
    expect(lent['Cross'], equals(x90),
        reason: 'après, Cross est traité comme du galop (seuil 13,0)');
    // ignore: avoid_print
    print('[TG103-T4] Cross distSpec avant=${crossAvant.toStringAsFixed(4)} '
        'apres=${lent['Cross']!.toStringAsFixed(4)}');
  });

  // ═══════════════════════════════════════════════════════════════════════
  // T5 — LES SEUILS 13,0 / 8,5 SONT BIEN LES VALEURS DE PRODUCTION
  // ═══════════════════════════════════════════════════════════════════════
  test('T5 — seuil frontière : 5000/384 = 13,02 (galop OK) / 5000/385 = 12,99',
      () {
    final ZtPartant a = _p(1, poids: 56.0, record: '6\'24"'); // 384 s
    final ZtPartant b = _p(1, poids: 56.0, record: '6\'25"'); // 385 s
    expect(5000 / a.recordEnSecondes, greaterThanOrEqualTo(13.0));
    expect(5000 / b.recordEnSecondes, lessThan(13.0));
    expect(5000 / b.recordEnSecondes, greaterThan(8.5));

    final double x90 = double.parse((b.scoreForme * 0.90).toStringAsFixed(4));
    final double x115 = double.parse((b.scoreForme * 1.15).toStringAsFixed(4));
    final (_, Map<String, ScoresCriteres> galop) =
        IaPronosticEngine.analyserCourseAvecCriteres(
            _course('Steeple Chase', record: '6\'25"'));
    final (_, Map<String, ScoresCriteres> trot) = IaPronosticEngine
        .analyserCourseAvecCriteres(_course('Attelé', record: '6\'25"'));
    // ignore: avoid_print
    print('[TG103-T5] 385s Steeple=${galop['1']!.distSpec.toStringAsFixed(4)} '
        'Attelé=${trot['1']!.distSpec.toStringAsFixed(4)} '
        'x0.90=$x90 x1.15=$x115');
    expect(double.parse(galop['1']!.distSpec.toStringAsFixed(4)), equals(x90));
    expect(double.parse(trot['1']!.distSpec.toStringAsFixed(4)), equals(x115));
  });

  // ═══════════════════════════════════════════════════════════════════════
  // T6 — GARDE STRUCTURELLE : une seule règle, l'ancienne liste a disparu
  // ═══════════════════════════════════════════════════════════════════════
  test('T6 — garde structurelle : plus aucune copie de la liste dans lib/',
      () {
    // L'ancienne expression (« plat » OU « haie » OU « steeple » écrits à la
    // main) ne doit plus exister dans lib/ : la règle est désormais portée
    // par UN prédicat unique (`estDisciplineGalop`).
    final RegExp ancienne = RegExp(
        r"contains\(\s*'plat'\s*\)\s*\|\|[\s\S]{0,200}?contains\(\s*'steeple'\s*\)");
    int occurrences = 0;
    final List<String> porteurs = <String>[];
    final Directory lib = Directory('lib');
    for (final FileSystemEntity e in lib.listSync(recursive: true)) {
      if (e is! File || !e.path.endsWith('.dart')) continue;
      // ⚠️ Analyse du CODE RÉEL : les commentaires de ligne sont retirés
      //    d'abord (la documentation cite l'ancienne expression pour mémoire,
      //    ce qui n'est pas une copie de la règle).
      final String s = e
          .readAsStringSync()
          .split('\n')
          .where((String l) => !l.trimLeft().startsWith('//'))
          .join('\n');
      final int n = ancienne.allMatches(s).length;
      if (n > 0) {
        occurrences += n;
        porteurs.add('${e.path} ($n)');
      }
    }
    // ignore: avoid_print
    print('[TG103-T6] occurrences de l\'ancienne liste dans lib/ : '
        '$occurrences $porteurs');
    expect(occurrences, equals(0),
        reason: 'la liste écrite à la main ne doit plus exister : deux copies '
            'divergentes étaient la cause de l\'exclusion de Cross');

    // Et le prédicat unique est bien employé aux DEUX sites du moteur.
    final String moteur =
        File('lib/services/ia_pronostic_engine.dart').readAsStringSync();
    final int appels = RegExp(r'estDisciplineGalop\s*\(')
        .allMatches(moteur)
        .length;
    // ignore: avoid_print
    print('[TG103-T6] appels estDisciplineGalop( dans le moteur : $appels');
    // 2 appels (critère P + critère H) + 1 occurrence dans un commentaire
    // au plus : on exige au moins 2 appels réels.
    expect(appels, greaterThanOrEqualTo(2),
        reason: 'les DEUX sites (poids porté, seuil de vitesse) doivent '
            'appeler le prédicat unique');
  });
}
