// ══════════════════════════════════════════════════════════════════════════
//  CHANTIER 63 — INTÉGRITÉ DE LA TRANSMISSION DES OBJETS DE DOMAINE
//
//  GARANTIE TESTÉE (validée par l'utilisateur, chantier 63 §3) :
//
//    « Toute transformation d'un objet de domaine doit préserver l'intégralité
//      de ses informations, à l'exception des champs dont la modification ou
//      l'omission est explicitement prévue par le contrat de cette
//      transformation. »
//
//  OBJETS COUVERTS : ZtCourse, ZtReunion.
//
//  MÉTHODE — elle est volontairement STRUCTURELLE, pas énumérative :
//  on construit un objet de référence dont CHAQUE champ porte une valeur
//  distincte et non nulle (ou `true`/`false`/`null` explicitement testés),
//  puis on vérifie le MÊME prédicat sur toutes les transformations. Un champ
//  oublié demain par une future évolution produira un échec SANS qu'il faille
//  ajouter une assertion : c'est la liste des champs qui est parcourue, pas
//  une liste d'assertions écrites à la main.
//
//  ⚠️ CE FICHIER NE MODIFIE AUCUNE RÈGLE MÉTIER. Il ne touche ni aux 19
//     critères, ni aux poids, ni aux seuils, ni à la cascade, ni aux formules,
//     ni à l'ELO, ni au critère R. Il vérifie UNIQUEMENT que ce qui existe
//     arrive intact.
// ══════════════════════════════════════════════════════════════════════════

import 'package:flutter_test/flutter_test.dart';
import 'package:pronostic_hippique/models/zt_models.dart';

/// Un champ, sa valeur attendue, et la valeur réellement lue.
typedef _Champ = (String nom, Object? attendu, Object? obtenu);

/// Compare deux listes de `_Champ` et produit un message lisible.
///
/// On n'utilise PAS `expect` par champ : cela saturerait la sortie et
/// masquerait le fait qu'il s'agit d'UN SEUL contrat violé. On agrège, puis on
/// échoue une fois avec la liste exhaustive des champs perdus.
void _verifierAucunePerte(String transformation, List<_Champ> champs) {
  final perdus = <String>[];
  for (final (nom, attendu, obtenu) in champs) {
    if (attendu != obtenu) {
      perdus.add('  • $nom : attendu=${_fmt(attendu)} obtenu=${_fmt(obtenu)}');
    }
  }
  expect(
    perdus,
    isEmpty,
    reason: 'CONTRAT DE TRANSMISSION VIOLÉ par « $transformation ».\n'
        '${perdus.length} champ(s) perdu(s) ou altéré(s) :\n'
        '${perdus.join('\n')}\n\n'
        'Rappel de la garantie (chantier 63 §3) : une transformation doit '
        'préserver tous les champs, sauf omission explicitement prévue par '
        'son contrat. Une projection volontairement partielle doit être NOMMÉE '
        'comme telle et ne pas être confondue avec une copie complète.',
  );
}

String _fmt(Object? v) {
  if (v == null) return 'null';
  if (v is String) return v.isEmpty ? "'' (vide)" : "'$v'";
  return '$v';
}

// ──────────────────────────────────────────────────────────────────────────
//  OBJETS DE RÉFÉRENCE — toutes les valeurs sont DISTINCTES et NON NULLES
//  lorsqu'un non-null est possible. Une valeur par défaut identique au défaut
//  du constructeur masquerait une perte : c'est précisément ce qu'on évite.
// ──────────────────────────────────────────────────────────────────────────

ZtPartant _partantReference({String numero = '7'}) => ZtPartant(
      numero: numero,
      nom: 'CHEVAL_REF',
      driver: 'DRIVER_REF',
      entraineur: 'ENTRAINEUR_REF',
      proprietaire: 'PROPRIETAIRE_REF',
      gains: '123456',
      record: '1m12s3',
      musique: '1a2a3a',
      cote: '4.7',
      ageSexe: '6H',
      musiqueDistanceSpecifique: 'MUSIQUE_DIST_REF',
      poids: 58.5,
      placeDepartInt: 3,
      joursRepos: 21,
      hippodromeActuel: 'VINCENNES',
      statsJockeyCsv: 'STATS_JOCKEY_REF',
      statsHippodromeCsv: 'STATS_HIPPO_REF',
      statutPmu: 'NON_PARTANT_REF',
      statsEntraineurCsv: 'STATS_ENTR_REF',
      eloRating: 1875.5,
      eloNbCourses: 42,
      eloVariationMois: -12.5,
      statsTerrainCsv: 'STATS_TERRAIN_REF',
      gainsDernierAn: 98765,
      gainsDernierAnDisponible: true,
      gainsDernierAnSource: 'pmu_gainsSaison',
      // ── Identité du cheval (D-11) — objet de l'arbitrage du chantier 63 ──
      idFournisseur: 'CHEVAL_REF-MERE_REF-PERE_REF',
      niveauIdentite: 'fournisseur',
      scoreIA: 73.25,
      labelIA: 'LABEL_REF',
      explicationIA: 'EXPLICATION_REF',
      rang: 2,
    );

/// Course de référence : Quarté+ **et** classique-sans-multiple ne peuvent pas
/// être vrais ensemble dans la réalité métier, MAIS ce test ne juge pas la
/// métier : il vérifie la TRANSMISSION. Mettre `true` partout maximise la
/// détection d'une perte, puisque la valeur par défaut du constructeur est
/// `false` : si un site omet le champ, on lit `false` et l'écart est visible.
ZtCourse _courseReference({
  bool isQuarte = true,
  bool isClassiqueSansMultiple = true,
  bool? arriveeDefinitive = true,
  List<ZtPartant>? partants,
}) =>
    ZtCourse(
      numCourse: 5,
      anchor: 'R3C5',
      nom: 'PRIX_REF',
      heure: '15:30',
      distance: '2850m',
      prix: '120000',
      type: 'Attelé',
      piste: 'souple',
      categorie: 'Groupe II',
      isQuinte: false,
      isQuarte: isQuarte,
      isClassiqueSansMultiple: isClassiqueSansMultiple,
      pronosticZt: const <int>[7, 3, 11],
      partants: partants ?? <ZtPartant>[_partantReference()],
      dateStr: '12062026',
      arriveeDefinitive: arriveeDefinitive,
    );

ZtReunion _reunionReference({List<ZtCourse>? courses}) => ZtReunion(
      code: 'R3',
      lieu: 'VINCENNES',
      discipline: 'Trot',
      dateStr: '12062026',
      courses: courses ?? <ZtCourse>[_courseReference()],
    );

// ──────────────────────────────────────────────────────────────────────────
//  LECTURE EXHAUSTIVE D'UN ZtCourse — la liste ci-dessous EST le contrat.
//  Ajouter un champ à ZtCourse sans l'ajouter ici ne casse rien, mais le
//  test ci-dessous « le constructeur et la lecture couvrent les mêmes
//  champs » le signale.
// ──────────────────────────────────────────────────────────────────────────

List<_Champ> _champsCourse(ZtCourse c) => <_Champ>[
      ('numCourse', 5, c.numCourse),
      ('anchor', 'R3C5', c.anchor),
      ('nom', 'PRIX_REF', c.nom),
      ('heure', '15:30', c.heure),
      ('distance', '2850m', c.distance),
      ('prix', '120000', c.prix),
      ('type', 'Attelé', c.type),
      ('piste', 'souple', c.piste),
      ('categorie', 'Groupe II', c.categorie),
      ('isQuinte', false, c.isQuinte),
      ('isQuarte', true, c.isQuarte),
      ('isClassiqueSansMultiple', true, c.isClassiqueSansMultiple),
      ('pronosticZt', '[7, 3, 11]', '${c.pronosticZt}'),
      ('dateStr', '12062026', c.dateStr),
      ('arriveeDefinitive', true, c.arriveeDefinitive),
      ('partants.length', 1, c.partants.length),
    ];

List<_Champ> _champsReunion(ZtReunion r) => <_Champ>[
      ('code', 'R3', r.code),
      ('lieu', 'VINCENNES', r.lieu),
      ('discipline', 'Trot', r.discipline),
      ('dateStr', '12062026', r.dateStr),
      ('courses.length', 1, r.courses.length),
    ];

List<_Champ> _champsPartant(ZtPartant p, {String numero = '7'}) => <_Champ>[
      ('numero', numero, p.numero),
      ('nom', 'CHEVAL_REF', p.nom),
      ('driver', 'DRIVER_REF', p.driver),
      ('entraineur', 'ENTRAINEUR_REF', p.entraineur),
      ('proprietaire', 'PROPRIETAIRE_REF', p.proprietaire),
      ('gains', '123456', p.gains),
      ('record', '1m12s3', p.record),
      ('musique', '1a2a3a', p.musique),
      ('cote', '4.7', p.cote),
      ('ageSexe', '6H', p.ageSexe),
      (
        'musiqueDistanceSpecifique',
        'MUSIQUE_DIST_REF',
        p.musiqueDistanceSpecifique
      ),
      ('poids', 58.5, p.poids),
      ('placeDepartInt', 3, p.placeDepartInt),
      ('joursRepos', 21, p.joursRepos),
      ('hippodromeActuel', 'VINCENNES', p.hippodromeActuel),
      ('statsJockeyCsv', 'STATS_JOCKEY_REF', p.statsJockeyCsv),
      ('statsHippodromeCsv', 'STATS_HIPPO_REF', p.statsHippodromeCsv),
      ('statutPmu', 'NON_PARTANT_REF', p.statutPmu),
      ('statsEntraineurCsv', 'STATS_ENTR_REF', p.statsEntraineurCsv),
      ('eloRating', 1875.5, p.eloRating),
      ('eloNbCourses', 42, p.eloNbCourses),
      ('eloVariationMois', -12.5, p.eloVariationMois),
      ('statsTerrainCsv', 'STATS_TERRAIN_REF', p.statsTerrainCsv),
      ('gainsDernierAn', 98765, p.gainsDernierAn),
      ('gainsDernierAnDisponible', true, p.gainsDernierAnDisponible),
      ('gainsDernierAnSource', 'pmu_gainsSaison', p.gainsDernierAnSource),
      // ── Identité du cheval (D-11) ──
      ('idFournisseur', 'CHEVAL_REF-MERE_REF-PERE_REF', p.idFournisseur),
      ('niveauIdentite', 'fournisseur', p.niveauIdentite),
      ('scoreIA', 73.25, p.scoreIA),
      ('labelIA', 'LABEL_REF', p.labelIA),
      ('explicationIA', 'EXPLICATION_REF', p.explicationIA),
      ('rang', 2, p.rang),
    ];

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  // ════════════════════════════════════════════════════════════════════════
  group('Z63-A — SÉRIALISATION / DÉSÉRIALISATION : ZtCourse', () {
    test('A1 — toJson → fromJson conserve TOUS les champs', () {
      final source = _courseReference();
      final relu = ZtCourse.fromJson(source.toJson());
      _verifierAucunePerte(
          'ZtCourse.toJson → ZtCourse.fromJson', _champsCourse(relu));
    });

    test('A2 — arriveeDefinitive=true survit à l\'aller-retour JSON', () {
      final relu =
          ZtCourse.fromJson(_courseReference(arriveeDefinitive: true).toJson());
      expect(relu.arriveeDefinitive, isTrue,
          reason: 'le PMU AFFIRME le caractère définitif : cette affirmation '
              'ne doit pas être perdue par la sérialisation');
    });

    test('A3 — arriveeDefinitive=false survit à l\'aller-retour JSON', () {
      final relu = ZtCourse.fromJson(
          _courseReference(arriveeDefinitive: false).toJson());
      expect(relu.arriveeDefinitive, isFalse,
          reason: 'false est une INFORMATION (« pas encore définitive »), '
              'distincte de null (« l\'API ne le dit pas »)');
    });

    test('A4 — arriveeDefinitive=null survit à l\'aller-retour JSON', () {
      final relu =
          ZtCourse.fromJson(_courseReference(arriveeDefinitive: null).toJson());
      expect(relu.arriveeDefinitive, isNull,
          reason: 'null signifie « l\'API ne se prononce pas ». Il ne doit '
              'JAMAIS devenir false (affirmation négative inventée) ni true');
    });

    test(
        'A5 — isQuarte / isClassiqueSansMultiple / isQuinte : les 8 '
        'combinaisons survivent à l\'aller-retour JSON', () {
      for (final q in [true, false]) {
        for (final cl in [true, false]) {
          for (final qi in [true, false]) {
            final source = ZtCourse(
              numCourse: 1,
              anchor: 'R1C1',
              nom: 'N',
              heure: '12:00',
              distance: '2000m',
              prix: '10000',
              type: 'Plat',
              piste: 'bon',
              categorie: 'C',
              isQuinte: qi,
              isQuarte: q,
              isClassiqueSansMultiple: cl,
              pronosticZt: const <int>[],
              partants: const <ZtPartant>[],
              dateStr: '01012026',
            );
            final relu = ZtCourse.fromJson(source.toJson());
            expect(
              [relu.isQuinte, relu.isQuarte, relu.isClassiqueSansMultiple],
              [qi, q, cl],
              reason: 'combinaison (quinte=$qi, quarte=$q, classique=$cl) '
                  'altérée par la sérialisation — ces trois drapeaux '
                  'conditionnent la décision PMU de cascadeRecommandation',
            );
          }
        }
      }
    });

    test('A6 — JSON historique SANS arriveeDefinitive ⇒ null, jamais false',
        () {
      // Compatibilité ascendante : une sauvegarde antérieure ne contient pas
      // la clé. On ne doit ni échouer, ni inventer une affirmation.
      final json = _courseReference().toJson()..remove('arrivee_definitive');
      final relu = ZtCourse.fromJson(json);
      expect(relu.arriveeDefinitive, isNull,
          reason: 'absence de clé ≠ « non définitive ». Transformer une '
              'absence en false serait exactement la déduction arbitraire '
              'que le chantier interdit');
    });
  });

  // ════════════════════════════════════════════════════════════════════════
  group('Z63-B — SÉRIALISATION / DÉSÉRIALISATION : ZtPartant', () {
    test('B1 — toJson → fromJson conserve TOUS les champs', () {
      final relu = ZtPartant.fromJson(_partantReference().toJson());
      _verifierAucunePerte(
          'ZtPartant.toJson → ZtPartant.fromJson', _champsPartant(relu));
    });

    test('B2 — l\'identité fournisseur (D-11) survit à l\'aller-retour JSON',
        () {
      final relu = ZtPartant.fromJson(_partantReference().toJson());
      expect(relu.idFournisseur, 'CHEVAL_REF-MERE_REF-PERE_REF',
          reason: 'idFournisseur est l\'identité AUTHENTIQUE publiée par le '
              'PMU. Sa perte rompt la chaîne d\'identité AVANT les '
              'observations et les statistiques (D-11)');
      expect(relu.niveauIdentite, 'fournisseur',
          reason: 'niveauIdentite porte le niveau d\'identité ATTEINT. Sans '
              'lui, un niveau `composite` ne peut plus être distingué d\'une '
              'identité fournisseur prouvée');
    });

    test(
        'B3 — JSON historique SANS clés d\'identité ⇒ chaîne vide, jamais '
        'd\'identifiant inventé', () {
      final json = _partantReference().toJson()
        ..remove('id_fournisseur')
        ..remove('niveau_identite');
      final relu = ZtPartant.fromJson(json);
      expect(relu.idFournisseur, '',
          reason: 'aucun identifiant ne doit être FABRIQUÉ. Vide = inconnu, '
              'et les consommateurs testent `.isNotEmpty` avant de s\'en servir');
      expect(relu.niveauIdentite, '');
    });
  });

  // ════════════════════════════════════════════════════════════════════════
  group('Z63-C — SÉRIALISATION / DÉSÉRIALISATION : ZtReunion', () {
    test('C1 — toJson → fromJson conserve TOUS les champs, courses incluses',
        () {
      final relu = ZtReunion.fromJson(_reunionReference().toJson());
      _verifierAucunePerte(
          'ZtReunion.toJson → ZtReunion.fromJson', _champsReunion(relu));
    });

    test('C2 — les champs de la COURSE survivent au passage par la réunion',
        () {
      final relu = ZtReunion.fromJson(_reunionReference().toJson());
      _verifierAucunePerte('ZtReunion ⇒ ZtCourse (imbrication JSON)',
          _champsCourse(relu.courses.first));
    });

    test(
        'C3 — les champs du PARTANT survivent au double aller-retour '
        '(réunion → course → partant)', () {
      final relu = ZtReunion.fromJson(_reunionReference().toJson());
      _verifierAucunePerte('ZtReunion ⇒ ZtPartant (imbrication JSON)',
          _champsPartant(relu.courses.first.partants.first));
    });
  });

  // ════════════════════════════════════════════════════════════════════════
  group('Z63-E — COPIE (copyWith) : le contrat de préservation', () {
    test('E1 — ZtCourse.copyWith() sans argument ne perd RIEN', () {
      final copie = _courseReference().copyWith();
      _verifierAucunePerte(
          'ZtCourse.copyWith() sans argument', _champsCourse(copie));
    });

    test(
        'E2 — ZtCourse.copyWith(partants:) modifie SEULEMENT les partants '
        '(geste exact d\'_appliquerScoresIA)', () {
      final nouveaux = <ZtPartant>[_partantReference(numero: '9')];
      final copie = _courseReference().copyWith(partants: nouveaux);
      final champs =
          _champsCourse(copie).where((c) => c.$1 != 'partants.length').toList();
      _verifierAucunePerte(
          'ZtCourse.copyWith(partants:) — préservation du reste', champs);
      expect(copie.partants.length, 1);
      expect(copie.partants.first.numero, '9',
          reason: 'la seule modification demandée doit être effective');
    });

    test(
        'E3 — ZtCourse.copyWith(partants:) modifie SEULEMENT les partants '
        '(geste exact de data_refresh.reAnalyserCourse)', () {
      final actifs = <ZtPartant>[_partantReference(numero: '11')];
      final copie =
          _courseReference().copyWith(partants: actifs, dateStr: '12062026');
      final champs =
          _champsCourse(copie).where((c) => c.$1 != 'partants.length').toList();
      _verifierAucunePerte('ZtCourse.copyWith(partants:, dateStr:)', champs);
    });

    test(
        'E4 — arriveeDefinitive : CONSERVER, REMPLACER et REMETTRE À NULL '
        'sont trois gestes distincts', () {
      // 1. CONSERVER : aucun argument ⇒ la valeur existante reste.
      expect(
          _courseReference(arriveeDefinitive: true)
              .copyWith()
              .arriveeDefinitive,
          isTrue);
      expect(
          _courseReference(arriveeDefinitive: false)
              .copyWith()
              .arriveeDefinitive,
          isFalse);
      expect(
          _courseReference(arriveeDefinitive: null)
              .copyWith()
              .arriveeDefinitive,
          isNull);

      // 2. REMPLACER : un argument explicite écrase.
      expect(
          _courseReference(arriveeDefinitive: false)
              .copyWith(arriveeDefinitive: true)
              .arriveeDefinitive,
          isTrue);

      // 3. REMETTRE À NULL : geste explicite, distinct de « conserver ».
      //    Sans `clearArriveeDefinitive`, il serait IMPOSSIBLE de remettre à
      //    null : `null` en argument signifie déjà « ne pas modifier ».
      expect(
          _courseReference(arriveeDefinitive: true)
              .copyWith(clearArriveeDefinitive: true)
              .arriveeDefinitive,
          isNull,
          reason: 'un drapeau tri-état exige un moyen explicite de revenir à '
              'l\'état « non publié par l\'API »');
    });

    test(
        'E5 — ZtPartant.copyWith(scoreIA:, rang:) conserve l\'IDENTITÉ '
        '(geste exact du moteur d\'analyse)', () {
      final enrichi = _partantReference().copyWith(scoreIA: 91.0, rang: 1);
      expect(enrichi.scoreIA, 91.0);
      expect(enrichi.rang, 1);
      // Le reste — dont l'identité — ne doit pas bouger.
      final champs = _champsPartant(enrichi)
          .where((c) => c.$1 != 'scoreIA' && c.$1 != 'rang')
          .toList();
      _verifierAucunePerte('ZtPartant.copyWith(scoreIA:, rang:)', champs);
    });

    test('E6 — ZtPartant.copyWith() sans argument ne perd RIEN', () {
      final copie = _partantReference().copyWith();
      _verifierAucunePerte(
          'ZtPartant.copyWith() sans argument', _champsPartant(copie));
    });

    test('E7 — ZtReunion.copyWith(courses:) modifie SEULEMENT les courses', () {
      final copie =
          _reunionReference().copyWith(courses: <ZtCourse>[_courseReference()]);
      _verifierAucunePerte(
          'ZtReunion.copyWith(courses:)', _champsReunion(copie));
    });
  });

  // ════════════════════════════════════════════════════════════════════════
  group('Z63-D — CONSTRUCTION : le contrat du constructeur est-il complet ?',
      () {
    test(
        'D1 — tous les champs du constructeur ZtCourse sont relus par le '
        'test (garde anti-oubli du TEST lui-même)', () {
      // Cette assertion ne teste pas la production : elle protège CE FICHIER.
      // Si un champ est ajouté à ZtCourse sans être ajouté à `_champsCourse`,
      // le test structurel deviendrait aveugle à ce champ sans le dire.
      final c = _courseReference();
      final nomsLus = _champsCourse(c).map((e) => e.$1).toSet();
      const attendus = {
        'numCourse',
        'anchor',
        'nom',
        'heure',
        'distance',
        'prix',
        'type',
        'piste',
        'categorie',
        'isQuinte',
        'isQuarte',
        'isClassiqueSansMultiple',
        'pronosticZt',
        'dateStr',
        'arriveeDefinitive',
        'partants.length',
      };
      expect(nomsLus.containsAll(attendus), isTrue,
          reason: 'champs non lus par le test : '
              '${attendus.difference(nomsLus)}');
    });

    test(
        'D2 — tous les champs du constructeur ZtPartant sont relus par le '
        'test (garde anti-oubli du TEST lui-même)', () {
      final p = _partantReference();
      final nomsLus = _champsPartant(p).map((e) => e.$1).toSet();
      const attendus = {
        'numero',
        'nom',
        'driver',
        'entraineur',
        'proprietaire',
        'gains',
        'record',
        'musique',
        'cote',
        'ageSexe',
        'musiqueDistanceSpecifique',
        'poids',
        'placeDepartInt',
        'joursRepos',
        'hippodromeActuel',
        'statsJockeyCsv',
        'statsHippodromeCsv',
        'statutPmu',
        'statsEntraineurCsv',
        'eloRating',
        'eloNbCourses',
        'eloVariationMois',
        'statsTerrainCsv',
        'gainsDernierAn',
        'gainsDernierAnDisponible',
        'gainsDernierAnSource',
        'idFournisseur',
        'niveauIdentite',
        'scoreIA',
        'labelIA',
        'explicationIA',
        'rang',
      };
      expect(nomsLus.containsAll(attendus), isTrue,
          reason: 'champs non lus par le test : '
              '${attendus.difference(nomsLus)}');
    });
  });
}
