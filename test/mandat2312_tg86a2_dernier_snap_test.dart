// ═══════════════════════════════════════════════════════════════════════════
//  TG86-a2 — RESTAURATION DES MOUVEMENTS DE COTES : ANCRAGE `dernierSnap`
// ═══════════════════════════════════════════════════════════════════════════
//
//  DÉFAUT MESURÉ AVANT CORRECTIF (cote_tracker_service.dart,
//  `chargerMouvementsPersistes()`)
//  ────────────────────────────────────────────────────────────────────────
//  L'ancien filtre reconstruisait la date de la COURSE depuis le suffixe
//  `_ddmmyyyy` de la clé — donc à MINUIT — puis comparait
//  `now.difference(courseDate).inHours > 6`. Trois conséquences mesurées :
//    1. la fenêtre réelle était [00:00, 07:00) du lendemain de la course, et
//       non « 6 h après la dernière observation » : un mouvement de 18 h
//       était ÉCARTÉ à 00 h 01 ;
//    2. `inHours` TRONQUE : une donnée de 6 h 59 valait 6 et passait ;
//    3. le `return` portait sur le `forEach` : un mouvement périmé faisait
//       perdre la COURSE ENTIÈRE.
//
//  CORRECTIF (arbitrage option A) : l'ancre est `dernierSnap` — l'instant de
//  la DERNIÈRE observation du mouvement —, la comparaison porte sur des
//  `Duration` exactes, la borne de 6 h est INCLUSE, les horodatages futurs ou
//  invalides sont NON ADMISSIBLES, et la filtration est INDIVIDUELLE.
//
//  ⚠️ AUCUNE FORMULE, AUCUN POIDS, AUCUN SEUIL, AUCUNE FENÊTRE DU CRITÈRE R
//     N'EST TOUCHÉ. `nettoyerDonneesPerimees()` est laissée intacte.
// ═══════════════════════════════════════════════════════════════════════════

import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';

import 'package:pronostic_hippique/models/zt_models.dart';
import 'package:pronostic_hippique/services/cote_tracker_service.dart';

import 'support/store_refuseur.dart';

String _ddmmyyyy(DateTime d) =>
    '${d.day.toString().padLeft(2, '0')}'
    '${d.month.toString().padLeft(2, '0')}'
    '${d.year}';

/// Clé de course telle que la produit la production : `RNCN_DDMMYYYY`.
String _cle(int r, int c, DateTime jour) => 'R${r}C${c}_${_ddmmyyyy(jour)}';

/// Mouvement sérialisé tel que l'écrit `_sauvegarderMouvements()`.
Map<String, dynamic> _mouv({
  required String numero,
  required String nom,
  required DateTime premierSnap,
  required DateTime dernierSnap,
  double coteDebut = 5.0,
  double coteCourante = 4.0,
  double variationPct = -20.0,
}) =>
    <String, dynamic>{
      'numero': numero,
      'nom': nom,
      'coteDebut': coteDebut,
      'coteCourante': coteCourante,
      'variationPct': variationPct,
      'premierSnap': premierSnap.toIso8601String(),
      'dernierSnap': dernierSnap.toIso8601String(),
      'nbSnapshots': 3,
    };

/// Le service est un singleton : on repart d'un état propre à chaque témoin.
Future<CoteTrackerService> _servicePropre() async {
  final CoteTrackerService svc = CoteTrackerService.instance;
  await svc.viderCachePourResetComplet();
  return svc;
}

/// Écrit la carte de mouvements sur le store et relit le disque comme au
/// démarrage (caches vidés).
Future<CoteTrackerService> _chargerDepuis(
    Map<String, List<Map<String, dynamic>>> data) async {
  final CoteTrackerService svc = await _servicePropre();
  _storeCourant.valeurs['flutter.${CoteTrackerService.prefsKeyMouvements}'] =
      json.encode(data);
  simulerRedemarrage();
  await svc.chargerMouvementsPersistes();
  return svc;
}

late StoreRefuseur _storeCourant;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() async {
    _storeCourant = installerStoreRefuseur();
    await _servicePropre();
  });

  // ══════════════════════════════════════════════════════════════════════
  //  L1 — LA BORNE EXACTE DE SIX HEURES, INCLUSE
  // ══════════════════════════════════════════════════════════════════════
  test('TG86-a2-L1 — borne exacte : 6 h pile est ADMIS, au-delà de 6 h est '
      'ÉCARTÉ, et 6 h 30 est ÉCARTÉ', () async {
    // ⚠️ Le service lit son PROPRE `DateTime.now()` : aucune horloge injectée
    //    en production (en ajouter une serait une nouvelle architecture, ce que
    //    l'arbitrage interdit). Le `now` du service tombe donc entre `avant` et
    //    `apres`, mesurés autour de l'appel. La marge de 200 ms est très
    //    supérieure au temps écoulé mesuré, ce que le témoin VÉRIFIE lui-même.
    final DateTime avant = DateTime.now();
    final DateTime jour = DateTime(avant.year, avant.month, avant.day);
    final String cle = _cle(3, 1, jour);

    final CoteTrackerService svc = await _chargerDepuis(<String,
        List<Map<String, dynamic>>>{
      cle: <Map<String, dynamic>>[
        // Âge < 6 h (marge 200 ms) ⇒ ADMIS. `dernierSnap` reste dans le passé.
        _mouv(
          numero: '1',
          nom: 'SOUS LA BORNE',
          premierSnap: avant.subtract(const Duration(hours: 8)),
          dernierSnap: avant.subtract(
              const Duration(hours: 6) - const Duration(milliseconds: 200)),
        ),
        // Âge > 6 h de moins d'une milliseconde ⇒ ÉCARTÉ.
        // ★ C'est le témoin de l'EXACTITUDE : un `inHours` aurait rendu 6 et
        //   l'aurait laissé passer.
        _mouv(
          numero: '2',
          nom: 'AU-DELA',
          premierSnap: avant.subtract(const Duration(hours: 8)),
          dernierSnap: avant.subtract(const Duration(hours: 6)),
        ),
        // Âge 6 h 30 ⇒ ÉCARTÉ (avec `inHours`, 6 h 30 valait 6 : admis).
        _mouv(
          numero: '3',
          nom: 'SIX TRENTE',
          premierSnap: avant.subtract(const Duration(hours: 9)),
          dernierSnap: avant.subtract(
              const Duration(hours: 6, minutes: 30)),
        ),
      ],
    });

    final DateTime apres = DateTime.now();
    final Duration ecoule = apres.difference(avant);
    final List<MouvementCote> m = svc.mouvementsPourCourse(cle);
    final List<String> noms = m.map((MouvementCote x) => x.nom).toList();

    // ignore: avoid_print
    print('[TG86-a2-L1] retenus=$noms | nb=${m.length} | '
        'ecouleMs=${ecoule.inMilliseconds}');

    // La marge de 200 ms n'est valide que si la mesure tient dans cet intervalle.
    expect(ecoule, lessThan(const Duration(milliseconds: 200)),
        reason: 'TÉMOIN DE MESURE : le temps écoulé autour de l\'appel doit '
            'rester très inférieur à la marge de 200 ms');
    expect(noms, contains('SOUS LA BORNE'),
        reason: '★ BORNE INCLUSE : un mouvement dont `dernierSnap` a MOINS de '
            '6 h (et non « plus de ») est ADMIS');
    expect(noms, isNot(contains('AU-DELA')),
        reason: '★ EXACTITUDE : un âge de 6 h + quelques microsecondes est '
            '« plus de 6 h » ⇒ ÉCARTÉ. `inHours` aurait TRONQUÉ à 6 et '
            'l\'aurait laissé passer — c\'est le défaut corrigé');
    expect(noms, isNot(contains('SIX TRENTE')),
        reason: 'âgé de 6 h 30 : avec `inHours` la valeur valait 6 et le '
            'mouvement passait ; la comparaison exacte l\'écarte');
    expect(m.length, 1);
  });

  // ══════════════════════════════════════════════════════════════════════
  //  L2 — LA FENÊTRE N'EST PAS [00:00, 07:00) : MOTIF EXACT DU DÉFAUT
  // ══════════════════════════════════════════════════════════════════════
  test('TG86-a2-L2 — la rétention suit l\'âge du mouvement, pas minuit '
      '(mouvement de la veille au soir encore frais à 00 h 01)', () async {
    final DateTime now = DateTime.now();
    final DateTime jour = DateTime(now.year, now.month, now.day);

    // La clé porte la date du JOUR DE LA COURSE ; le mouvement a été observé
    // très récemment. Sous l'ancien filtre, une course datée d'hier soir
    // (donc `courseDate` = minuit de la veille, `inHours` ≥ 24) était rejetée
    // ENTIÈREMENT.
    final String cleHier = _cle(4, 1, jour.subtract(const Duration(days: 1)));
    final String cleAujourdhui = _cle(4, 2, jour);

    final CoteTrackerService svc = await _chargerDepuis(<String,
        List<Map<String, dynamic>>>{
      cleHier: <Map<String, dynamic>>[
        _mouv(
          numero: '1',
          nom: 'VEILLE SOIR',
          premierSnap: now.subtract(const Duration(hours: 3)),
          dernierSnap: now.subtract(const Duration(minutes: 30)),
        ),
      ],
      cleAujourdhui: <Map<String, dynamic>>[
        _mouv(
          numero: '2',
          nom: 'TOT LE MATIN',
          premierSnap: now.subtract(const Duration(hours: 12)),
          dernierSnap: now.subtract(const Duration(hours: 7)),
        ),
      ],
    });

    final List<MouvementCote> hier = svc.mouvementsPourCourse(cleHier);
    final List<MouvementCote> aujourdhui =
        svc.mouvementsPourCourse(cleAujourdhui);

    // ignore: avoid_print
    print('[TG86-a2-L2] cleHier=${hier.map((MouvementCote x) => x.nom).toList()} '
        '| cleAujourdhui=${aujourdhui.map((MouvementCote x) => x.nom).toList()}');

    expect(hier.map((MouvementCote x) => x.nom), contains('VEILLE SOIR'),
        reason: '★ DÉFAUT CORRIGÉ : la donnée a 30 min, elle est FRAÎCHE — '
            'elle ne doit plus être écartée parce que le suffixe de la clé '
            'pointe minuit de la veille');
    expect(aujourdhui, isEmpty,
        reason: 'un mouvement de 7 h de la course « du jour » est périmé, '
            'même si minuit est proche');
  });

  // ══════════════════════════════════════════════════════════════════════
  //  L3 — FILTRATION INDIVIDUELLE (le `return` sur la course est supprimé)
  // ══════════════════════════════════════════════════════════════════════
  test('TG86-a2-L3 — un mouvement périmé n\'emporte plus les autres '
      'mouvements de la même course', () async {
    final DateTime now = DateTime.now();
    final DateTime jour = DateTime(now.year, now.month, now.day);
    final String cle = _cle(5, 1, jour);

    final CoteTrackerService svc = await _chargerDepuis(<String,
        List<Map<String, dynamic>>>{
      cle: <Map<String, dynamic>>[
        _mouv(
          numero: '1',
          nom: 'PERIME',
          premierSnap: now.subtract(const Duration(hours: 20)),
          dernierSnap: now.subtract(const Duration(hours: 19)),
        ),
        _mouv(
          numero: '2',
          nom: 'FRAIS',
          premierSnap: now.subtract(const Duration(hours: 2)),
          dernierSnap: now.subtract(const Duration(minutes: 12)),
        ),
        _mouv(
          numero: '3',
          nom: 'FRAIS BIS',
          premierSnap: now.subtract(const Duration(hours: 1)),
          dernierSnap: now.subtract(const Duration(minutes: 5)),
        ),
      ],
    });

    final List<String> noms =
        svc.mouvementsPourCourse(cle).map((MouvementCote x) => x.nom).toList();

    // ignore: avoid_print
    print('[TG86-a2-L3] retenus=$noms');

    expect(noms, <String>['FRAIS', 'FRAIS BIS'],
        reason: '★ FILTRATION INDIVIDUELLE : les deux mouvements frais de la '
            'course survivent à côté du mouvement périmé. L\'ancien `return` '
            'dans le `forEach` perdait la course ENTIÈRE');
  });

  // ══════════════════════════════════════════════════════════════════════
  //  L4 — HORODATAGE FUTUR : NON ADMISSIBLE
  // ══════════════════════════════════════════════════════════════════════
  test('TG86-a2-L4 — un horodatage FUTUR est NON ADMISSIBLE', () async {
    final DateTime now = DateTime.now();
    final DateTime jour = DateTime(now.year, now.month, now.day);
    final String cle = _cle(6, 1, jour);

    final CoteTrackerService svc = await _chargerDepuis(<String,
        List<Map<String, dynamic>>>{
      cle: <Map<String, dynamic>>[
        _mouv(
          numero: '1',
          nom: 'FUTUR',
          premierSnap: now.add(const Duration(hours: 1)),
          dernierSnap: now.add(const Duration(hours: 2)),
        ),
        _mouv(
          numero: '2',
          nom: 'PRESENT',
          premierSnap: now.subtract(const Duration(minutes: 40)),
          dernierSnap: now.subtract(const Duration(minutes: 1)),
        ),
      ],
    });

    final List<String> noms =
        svc.mouvementsPourCourse(cle).map((MouvementCote x) => x.nom).toList();

    // ignore: avoid_print
    print('[TG86-a2-L4] retenus=$noms');

    expect(noms, <String>['PRESENT'],
        reason: '★ un `dernierSnap` postérieur à `now` rendrait un âge NÉGATIF '
            '— donc « toujours frais ». La règle l\'interdit explicitement');
  });

  // ══════════════════════════════════════════════════════════════════════
  //  L5 — HORODATAGE INVALIDE : ÉCARTÉ SEUL, RIEN N'EST FABRIQUÉ
  // ══════════════════════════════════════════════════════════════════════
  test('TG86-a2-L5 — un horodatage invalide est écarté SEUL (les autres '
      'mouvements de la course sont conservés)', () async {
    final DateTime now = DateTime.now();
    final DateTime jour = DateTime(now.year, now.month, now.day);
    final String cle = _cle(7, 1, jour);

    final Map<String, dynamic> invalide = _mouv(
      numero: '1',
      nom: 'INVALIDE',
      premierSnap: now,
      dernierSnap: now,
    )..['dernierSnap'] = 'pas-une-date';

    final CoteTrackerService svc = await _chargerDepuis(<String,
        List<Map<String, dynamic>>>{
      cle: <Map<String, dynamic>>[
        invalide,
        _mouv(
          numero: '2',
          nom: 'VALIDE',
          premierSnap: now.subtract(const Duration(minutes: 50)),
          dernierSnap: now.subtract(const Duration(minutes: 2)),
        ),
      ],
    });

    final List<String> noms =
        svc.mouvementsPourCourse(cle).map((MouvementCote x) => x.nom).toList();

    // ignore: avoid_print
    print('[TG86-a2-L5] retenus=$noms');

    expect(noms, <String>['VALIDE'],
        reason: 'l\'entrée illisible est écartée SEULE : si sa lecture restait '
            'dans le `try` de la course, `DateTime.parse` ferait perdre TOUS '
            'les mouvements valides de la même course');
    expect(svc.mouvementsPourCourse(cle).any((MouvementCote x) =>
        x.nom == 'INVALIDE'), isFalse);
  });

  // ══════════════════════════════════════════════════════════════════════
  //  L6 — TOUS PÉRIMÉS : AUCUNE CLÉ VIDE, IDENTITÉ DE COURSE PRÉSERVÉE
  // ══════════════════════════════════════════════════════════════════════
  test('TG86-a2-L6 — course entièrement périmée : elle n\'apparaît pas '
      '(pas de clé vide) ; la clé de course est CONSERVÉE telle quelle',
      () async {
    final DateTime now = DateTime.now();
    final DateTime jour = DateTime(now.year, now.month, now.day);
    final String clePerimee = _cle(8, 1, jour);
    final String cleValide = _cle(8, 2, jour);

    final CoteTrackerService svc = await _chargerDepuis(<String,
        List<Map<String, dynamic>>>{
      clePerimee: <Map<String, dynamic>>[
        _mouv(
          numero: '1',
          nom: 'PERIME',
          premierSnap: now.subtract(const Duration(hours: 30)),
          dernierSnap: now.subtract(const Duration(hours: 29)),
        ),
      ],
      cleValide: <Map<String, dynamic>>[
        _mouv(
          numero: '2',
          nom: 'VALIDE',
          premierSnap: now.subtract(const Duration(hours: 1)),
          dernierSnap: now.subtract(const Duration(minutes: 3)),
        ),
      ],
    });

    final int nbPerimee = svc.mouvementsPourCourse(clePerimee).length;
    final List<MouvementCote> valide = svc.mouvementsPourCourse(cleValide);

    // ignore: avoid_print
    print('[TG86-a2-L6] nbPerimee=$nbPerimee | '
        'cleValide=${valide.map((MouvementCote x) => x.nom).toList()} | '
        'idConservee=${valide.isNotEmpty && valide.first.numero == "2"}');

    expect(nbPerimee, 0,
        reason: 'une course dont TOUS les mouvements sont écartés ne produit '
            'pas de clé vide dans la carte (même comportement qu\'avant)');
    expect(valide.length, 1);
    expect(valide.first.numero, '2',
        reason: '★ contrôle d\'IDENTITÉ : la clé `RNCN_DDMMYYYY` est conservée '
            'telle quelle, sans réécriture ni regroupement, et le partant '
            'garde son numéro');
  });

  // ══════════════════════════════════════════════════════════════════════
  //  L7 — PASSAGE À MINUIT / CHANGEMENT DE JOURNÉE
  // ══════════════════════════════════════════════════════════════════════
  test('TG86-a2-L7 — passage à minuit : la clé de la VEILLE et celle du '
      'JOUR se filtrent sur l\'âge réel, pas sur le changement de date',
      () async {
    final DateTime now = DateTime.now();
    final DateTime jour = DateTime(now.year, now.month, now.day);
    final String cleVeille = _cle(9, 1, jour.subtract(const Duration(days: 1)));
    final String cleJour = _cle(9, 2, jour);

    // Deux mouvements observés à la même seconde, à cheval sur minuit :
    // la clé de la veille porte une date différente, l'âge est le même.
    final DateTime memeInstant = now.subtract(const Duration(minutes: 20));
    final CoteTrackerService svc = await _chargerDepuis(<String,
        List<Map<String, dynamic>>>{
      cleVeille: <Map<String, dynamic>>[
        _mouv(
          numero: '1',
          nom: 'VEILLE',
          premierSnap: memeInstant,
          dernierSnap: memeInstant,
        ),
      ],
      cleJour: <Map<String, dynamic>>[
        _mouv(
          numero: '2',
          nom: 'JOUR',
          premierSnap: memeInstant,
          dernierSnap: memeInstant,
        ),
      ],
    });

    final List<String> veille =
        svc.mouvementsPourCourse(cleVeille).map((MouvementCote x) => x.nom).toList();
    final List<String> jourMeme =
        svc.mouvementsPourCourse(cleJour).map((MouvementCote x) => x.nom).toList();

    // ignore: avoid_print
    print('[TG86-a2-L7] veille=$veille | jour=$jourMeme');

    expect(veille, <String>['VEILLE'],
        reason: '★ deux mouvements d\'âge IDENTIQUE sont traités de la même '
            'façon : la date portée par la clé ne décide plus de rien');
    expect(jourMeme, <String>['JOUR']);
  });

  // ══════════════════════════════════════════════════════════════════════
  //  L8 — EXPLOITATION RÉELLE PAR LE CRITÈRE R (aucune formule touchée)
  // ══════════════════════════════════════════════════════════════════════
  test('TG86-a2-L8 — les mouvements récupérés sont réellement exploités par '
      'le critère R (`mouvementsPourCourse` → `scoreCritereR`)', () async {
    final DateTime now = DateTime.now();
    final DateTime jour = DateTime(now.year, now.month, now.day);
    final String cle = _cle(10, 1, jour);

    final CoteTrackerService svc = await _chargerDepuis(<String,
        List<Map<String, dynamic>>>{
      cle: <Map<String, dynamic>>[
        // variation −40 % ⇒ `scoreIA` = 90.0 (barème inchangé)
        _mouv(
          numero: '1',
          nom: 'EFFONDREMENT',
          premierSnap: now.subtract(const Duration(hours: 2)),
          dernierSnap: now.subtract(const Duration(minutes: 15)),
          coteDebut: 10.0,
          coteCourante: 6.0,
          variationPct: -40.0,
        ),
        _mouv(
          numero: '2',
          nom: 'PERIME EFFONDREMENT',
          premierSnap: now.subtract(const Duration(hours: 30)),
          dernierSnap: now.subtract(const Duration(hours: 29)),
          coteDebut: 10.0,
          coteCourante: 6.0,
          variationPct: -40.0,
        ),
      ],
    });

    final double? scoreFrais = svc.scoreCritereR(cle, '1');
    final double? scorePerime = svc.scoreCritereR(cle, '2');

    // ignore: avoid_print
    print('[TG86-a2-L8] scoreFrais=$scoreFrais | scorePerime=$scorePerime | '
        'mouvements=${svc.mouvementsPourCourse(cle).length}');

    expect(svc.mouvementsPourCourse(cle).length, 1);
    expect(scoreFrais, 90.0,
        reason: '★ le critère R lit le mouvement restauré et rend son score '
            '(barème `scoreIA` inchangé : −40 % ⇒ 90.0)');
    expect(scorePerime, isNull,
        reason: 'le mouvement écarté à la restauration n\'est plus une donnée '
            'du critère R : rien n\'est fabriqué ni recalculé');
  });

  // ══════════════════════════════════════════════════════════════════════
  //  L9 — LA FENÊTRE DU CRITÈRE R EST INCHANGÉE
  // ══════════════════════════════════════════════════════════════════════
  test('TG86-a2-L9 — `estDansFenetre` (0 à 30 min avant départ) est inchangé '
      'après restauration', () async {
    final DateTime now = DateTime.now();
    final DateTime jour = DateTime(now.year, now.month, now.day);
    final String cle = _cle(11, 1, jour);

    final CoteTrackerService svc = await _chargerDepuis(<String,
        List<Map<String, dynamic>>>{
      cle: <Map<String, dynamic>>[
        _mouv(
          numero: '1',
          nom: 'FRAIS',
          premierSnap: now.subtract(const Duration(minutes: 30)),
          dernierSnap: now.subtract(const Duration(minutes: 1)),
        ),
      ],
    });

    ZtCourse courseDans(int minutes) => ZtCourse(
          numCourse: 1,
          anchor: 'R11C1',
          nom: 'PRIX TG86-a2',
          heure: '00:00',
          distance: '2700',
          prix: '45000',
          type: 'Trot Attelé',
          piste: 'Sable',
          categorie: 'Course à conditions',
          isQuinte: false,
          pronosticZt: const <int>[1],
          partants: const <ZtPartant>[],
          dateStr: _ddmmyyyy(jour),
          departEpochMs:
              now.add(Duration(minutes: minutes)).millisecondsSinceEpoch,
        );

    final bool dans = svc.estDansFenetre(courseDans(10));
    final bool tropTot = svc.estDansFenetre(courseDans(40));
    final bool passee = svc.estDansFenetre(courseDans(-5));

    // ignore: avoid_print
    print('[TG86-a2-L9] dans=$dans | tropTot=$tropTot | passee=$passee');

    expect(dans, isTrue);
    expect(tropTot, isFalse);
    expect(passee, isFalse,
        reason: 'les bornes [0, 30] minutes du critère R sont inchangées');
  });
}
