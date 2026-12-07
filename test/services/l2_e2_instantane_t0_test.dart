// ═══════════════════════════════════════════════════════════════════════════
//  CHANTIER 56 — LOT 2 / É2 — MODÈLE T₀ : SÉRIALISATION, INTÉGRITÉ, IDENTITÉ
//
//  CE QUE CE FICHIER MESURE
//  ------------------------
//  Uniquement ce qui est mesurable SANS la base et SANS la méthode sœur :
//    • L2-2.2  : modèle + sérialisation/désérialisation SYMÉTRIQUES, sans clamp,
//                19 critères et 19 poids conservés sans perte ni arrondi ;
//    • L2-2.17 : CE4 — intégrité : l'empreinte de contenu est vérifiée à la
//                relecture, et le SHA-256 local est confronté à des vecteurs
//                de référence PUBLIÉS (sinon sa correction serait une
//                assertion non prouvée) ;
//    • L2-2.18 : CE5 — un instantané ALTÉRÉ est rejeté, jamais utilisé ;
//    • L2-2.6  : PARTIE « identité de course » seulement — `cleCourseCanonique`
//                est confrontée à la clé de PRODUCTION
//                `IaPronosticEngine.cleCourseMouvements` (accès
//                `@visibleForTesting`), cas nominaux ET cas de divergence
//                délibérée. La partie « identité des scores à 1e-9 » de L2-2.6
//                exige la méthode sœur : elle est donc encore OUVERTE et
//                n'est PAS revendiquée ici.
//
//  ⚠️ Ces tests n'écrivent RIEN : le modèle est pur, sans accès disque, sans
//     `IaMemoryService`. Ils ne peuvent donc pas contaminer l'apprentissage.
// ═══════════════════════════════════════════════════════════════════════════

import 'package:flutter_test/flutter_test.dart';

import 'package:pronostic_hippique/models/zt_models.dart';
import 'package:pronostic_hippique/services/ia_memory_models.dart'
    show ScoresCriteres;
import 'package:pronostic_hippique/services/ia_pronostic_engine.dart'
    show IaPronosticEngine;
import 'package:pronostic_hippique/services/instantane_t0.dart';

// ─── Construction d'une course de référence ────────────────────────────────
// Patron repris de `test/v7_d2h8_dates_test.dart` (mêmes champs, mêmes
// valeurs) pour que la course soit celle que la production sait construire.

ZtPartant _p(int n) => ZtPartant(
      numero: '$n',
      nom: 'CHEVAL_$n',
      driver: 'D$n',
      entraineur: 'E$n',
      proprietaire: 'P$n',
      gains: '${1000 * n}',
      record: '1\'10"0',
      musique: '1a2a3a4a5a',
      cote: '4.0',
      ageSexe: '5 M',
      poids: 57.0 + n,
      placeDepartInt: n,
      joursRepos: 10 + n,
      hippodromeActuel: 'VINCENNES',
      statsJockeyCsv: 'J|15|40|12',
      statsHippodromeCsv: 'V|20|45|15',
      statsEntraineurCsv: 'E|12|33|8',
      eloRating: 1500.0 + n * 10,
      eloNbCourses: 20,
      eloVariationMois: 5.0,
      statsTerrainCsv: 'bon|6|2|4',
      gainsDernierAn: n * 5000,
    );

ZtCourse _course({
  int numCourse = 3,
  String anchor = 'R2C3',
  String dateStr = '22112026',
  String type = 'Trot Attelé',
  int nbPartants = 8,
}) =>
    ZtCourse(
      numCourse: numCourse,
      anchor: anchor,
      nom: 'PRIX_DE_TEST',
      heure: '14:15',
      distance: '2700',
      prix: '50000',
      type: type,
      piste: 'Sable',
      categorie: 'D',
      isQuinte: true,
      pronosticZt: const [1, 2, 3, 4, 5],
      partants: List.generate(nbPartants, (j) => _p(j + 1)),
      dateStr: dateStr,
    );

/// Paramètres figés de référence : 19 poids effectifs, 19 poids complets.
ParametresFigesT0 _parametres({bool normalisation = true}) => ParametresFigesT0(
      poidsEffectifs: const <String, double>{
        'forme': 0.06,
        'gains': 0.06,
        'record': 0.06,
        'cote': 0.06,
        'constance': 0.06,
        'victoires': 0.06,
        'discipline': 0.06,
        'distSpec': 0.06,
        'jockey': 0.06,
        'repos': 0.06,
        'hippo': 0.06,
        'entraineur': 0.06,
        'elo': 0.06,
        'terrain': 0.08,
        'divergence': 0.06,
        'poidsRel': 0.06,
        'progression': 0.06,
        'mouvCote': 0.06,
        'placeDepart': 0.06,
      },
      poidsComplets: const <String, dynamic>{
        'nbMisesAJour': 42,
        'calibrationScore': 1.0,
        'forme': 0.06,
        'gains': 0.06,
        'record': 0.06,
        'cote': 0.06,
        'constance': 0.06,
        'victoires': 0.06,
        'discipline': 0.06,
        'distSpec': 0.06,
        'jockey': 0.06,
        'repos': 0.06,
        'hippo': 0.06,
        'entraineur': 0.06,
        'elo': 0.06,
        'terrain': 0.08,
        'divergence': 0.06,
        'poidsRel': 0.06,
        'progression': 0.06,
        'mouvCote': 0.06,
        'placeDepart': 0.06,
      },
      calibration: 1.0,
      minS: normalisation ? 41.5 : null,
      maxS: normalisation ? 87.25 : null,
      rangeS: normalisation ? 45.75 : null,
      ratioNorme: normalisation ? 0.60 : null,
      normalisationEffectuee: normalisation ? 1 : 0,
      motifSortie: normalisation ? null : 'range <= 1.0',
      // `poidsComplets` est une photographie : le modèle ne doit rien y toucher.
    );

/// Instantané de référence, avec une empreinte COHÉRENTE par construction.
InstantaneT0 _instantane({
  String cleCourse = 'R2C3_22112026',
  String cleIdentite = 'R2C3_22112026',
  DateTime? instantT0,
  DateTime? heureDepart,
  bool normalisation = true,
  double score1 = 91.0,
}) {
  final t0 = instantT0 ?? DateTime.utc(2026, 11, 22, 12, 5, 0);
  final hd = heureDepart ?? DateTime.utc(2026, 11, 22, 14, 15, 0);
  final bruts = <ScoreBrutT0>[
    ScoreBrutT0(
      numero: '1',
      scoreBrut: score1,
      criteres: const ScoresCriteres(
        forme: 61.0, gains: 42.5, record: 55.25, cote: 70.0, constance: 50.0,
        victoires: 33.0, discipline: 48.0, distSpec: 52.0, jockey: 44.0,
        repos: 60.0, hippo: 35.0, entraineur: 47.0, elo: 58.0, terrain: 51.0,
        divergence: 49.0, poidsRel: 63.0, progression: 56.0, mouvCote: 50.0,
        placeDepart: 53.0,
      ),
    ),
    ScoreBrutT0(
      numero: '2',
      scoreBrut: 78.125,
      criteres: ScoresCriteres.neutre(),
    ),
  ];
  final normalises = <ScoreNormaliseT0>[
    const ScoreNormaliseT0(numero: '1', scoreNormalise: 96.4, rangInitial: 1),
    const ScoreNormaliseT0(numero: '2', scoreNormalise: 82.0, rangInitial: 2),
  ];
  final sansEmpreinte = InstantaneT0(
    id: 'id-de-test',
    cleCourse: cleCourse,
    cleIdentite: cleIdentite,
    empreinte: '',
    instantT0: t0,
    heureDepart: hd,
    discipline: 'Trot',
    disciplineNormalisee: 'trot_attele',
    champ: const ChampT0(
      numerosAnalyses: <String>['1', '2'],
      nombrePartants: 2,
      numerosNonPartants: <String>['7'],
    ),
    arriveeGroupes: null,
    arriveeDefinitive: null,
    statutCourse: 'PROGRAMMEE',
    versionMoteur: kVersionMoteurIaPronostic,
    versionSchema: 5,
    parametres: _parametres(normalisation: normalisation),
    bruts: bruts,
    normalises: normalises,
    scoreNormaliseClampe: 0,
  );
  return InstantaneT0(
    id: sansEmpreinte.id,
    cleCourse: sansEmpreinte.cleCourse,
    cleIdentite: sansEmpreinte.cleIdentite,
    empreinte: sansEmpreinte.calculerEmpreinte(),
    instantT0: sansEmpreinte.instantT0,
    heureDepart: sansEmpreinte.heureDepart,
    discipline: sansEmpreinte.discipline,
    disciplineNormalisee: sansEmpreinte.disciplineNormalisee,
    champ: sansEmpreinte.champ,
    arriveeGroupes: sansEmpreinte.arriveeGroupes,
    arriveeDefinitive: sansEmpreinte.arriveeDefinitive,
    statutCourse: sansEmpreinte.statutCourse,
    versionMoteur: sansEmpreinte.versionMoteur,
    versionSchema: sansEmpreinte.versionSchema,
    parametres: sansEmpreinte.parametres,
    bruts: sansEmpreinte.bruts,
    normalises: sansEmpreinte.normalises,
    scoreNormaliseClampe: 0,
  );
}

void main() {
  // ─────────────────────────────────────────────────────────────────────────
  group('L2-2.2 — modèle et sérialisation symétriques', () {
    test('L2-2.2.a — toJson → fromJson → toJson est IDEMPOTENT', () {
      final a = _instantane();
      final j1 = a.toJson();
      final b = InstantaneT0.fromJson(j1);
      final j2 = b.toJson();
      expect(j2, equals(j1),
          reason: 'La désérialisation doit restituer EXACTEMENT le même '
              'contenu sérialisé : aucune valeur inventée, aucun arrondi.');
    });

    test('L2-2.2.b — aucune valeur n\'est clampée (C-PT:760)', () {
      // Scores HORS de [0,100] : le modèle doit les restituer TELLES QUELLES.
      // Un `clamp` masquerait une anomalie de mesure et rendrait T₀ faux.
      final a = _instantane(score1: 143.75);
      final b = InstantaneT0.fromJson(a.toJson());
      expect(b.bruts.first.scoreBrut, equals(143.75));
      expect(a.bruts.first.scoreBrut, equals(143.75));

      final negatif = _instantane(score1: -12.5);
      final nb = InstantaneT0.fromJson(negatif.toJson());
      expect(nb.bruts.first.scoreBrut, equals(-12.5));
    });

    test('L2-2.2.c — les 19 critères sont conservés SANS PERTE', () {
      final a = _instantane();
      final b = InstantaneT0.fromJson(a.toJson());
      final src = a.bruts.first.criteres;
      final dst = b.bruts.first.criteres;
      // Comparaison exhaustive des 19 champs, pas un échantillon.
      expect(
        <double>[
          dst.forme, dst.gains, dst.record, dst.cote, dst.constance,
          dst.victoires, dst.discipline, dst.distSpec, dst.jockey, dst.repos,
          dst.hippo, dst.entraineur, dst.elo, dst.terrain, dst.divergence,
          dst.poidsRel, dst.progression, dst.mouvCote, dst.placeDepart,
        ],
        equals(<double>[
          src.forme, src.gains, src.record, src.cote, src.constance,
          src.victoires, src.discipline, src.distSpec, src.jockey, src.repos,
          src.hippo, src.entraineur, src.elo, src.terrain, src.divergence,
          src.poidsRel, src.progression, src.mouvCote, src.placeDepart,
        ]),
        reason: 'Les 19 critères doivent traverser la sérialisation à '
            'l\'identique : c\'est la matière première de la reproductibilité.',
      );
      expect(
        <double>[
          dst.forme, dst.gains, dst.record, dst.cote, dst.constance,
          dst.victoires, dst.discipline, dst.distSpec, dst.jockey, dst.repos,
          dst.hippo, dst.entraineur, dst.elo, dst.terrain, dst.divergence,
          dst.poidsRel, dst.progression, dst.mouvCote, dst.placeDepart,
        ].length,
        equals(19),
      );
    });

    test('L2-2.2.d — les 19 poids effectifs sont conservés SANS PERTE', () {
      final a = _instantane();
      final b = InstantaneT0.fromJson(a.toJson());
      expect(b.parametres.poidsEffectifs.length, equals(19));
      expect(b.parametres.poidsEffectifs, equals(a.parametres.poidsEffectifs));
    });

    test('L2-2.2.e — sortie anticipée : normalisation_effectuee = 0 + motif',
        () {
      // Mesuré dans `_normaliserScores:226` : `if (range <= 1.0) return;`
      final a = _instantane(normalisation: false);
      expect(a.parametres.normalisationEffectuee, equals(0));
      expect(a.parametres.motifSortie, isNotNull);
      expect(a.parametres.motifSortie, equals('range <= 1.0'));
      expect(a.parametres.minS, isNull);
      expect(a.parametres.ratioNorme, isNull);

      final b = InstantaneT0.fromJson(a.toJson());
      expect(b.parametres.normalisationEffectuee, equals(0));
      expect(b.parametres.motifSortie, equals('range <= 1.0'));
      expect(b.parametres.minS, isNull,
          reason: 'Une valeur absente doit RESTER absente : aucun zéro inventé.');
    });

    test('L2-2.2.f — un format inconnu est REFUSÉ, pas interprété', () {
      final j = _instantane().toJson();
      j['format'] = 't0-v999';
      expect(() => InstantaneT0.fromJson(j), throwsFormatException,
          reason: 'Un format non reconnu ne doit jamais être lu « au mieux ».');
    });

    test('L2-2.2.g — heure de départ inconnue reste null (jamais inventée)', () {
      final a = InstantaneT0(
        id: _instantane().id,
        cleCourse: _instantane().cleCourse,
        cleIdentite: _instantane().cleIdentite,
        empreinte: _instantane().empreinte,
        instantT0: DateTime.utc(2026, 11, 22, 12, 5),
        heureDepart: null,
        discipline: 'Trot',
        disciplineNormalisee: 'trot_attele',
        champ: _instantane().champ,
        arriveeGroupes: null,
        arriveeDefinitive: null,
        statutCourse: null,
        versionMoteur: kVersionMoteurIaPronostic,
        versionSchema: 5,
        parametres: _parametres(),
        bruts: _instantane().bruts,
        normalises: _instantane().normalises,
        scoreNormaliseClampe: 0,
      );
      expect(a.toJson()['heure_depart'], isNull);
      expect(InstantaneT0.fromJson(a.toJson()).heureDepart, isNull,
          reason: 'Une heure inconnue ne doit pas devenir une heure arbitraire.');
    });
  });

  // ─────────────────────────────────────────────────────────────────────────
  group('L2-2.17 — CE4 : intégrité de l\'empreinte', () {
    test('L2-2.17.a — SHA-256 local confronté à des vecteurs de référence', () {
      // Vecteurs produits HORS du modèle (hors de ce fichier) par une
      // implémentation indépendante, puis recopiés ici comme attendus.
      expect(sha256HexPourTest(''),
          equals('e3b0c44298fc1c149afbf4c8996fb924'
              '27ae41e4649b934ca495991b7852b855'));
      expect(sha256HexPourTest('abc'),
          equals('ba7816bf8f01cfea414140de5dae2223'
              'b00361a396177a9cb410ff61f20015ad'));
      // Frontières de bloc : 55 (une seule passe de remplissage), 56, 63, 64
      // (bloc plein), 65 (second bloc entamé).
      expect(sha256HexPourTest('a' * 55),
          equals('9f4390f8d30c2dd92ec9f095b65e2b9a'
              'e9b0a925a5258e241c9f1e910f734318'));
      expect(sha256HexPourTest('a' * 56),
          equals('b35439a4ac6f0948b6d6f9e3c6af0f5f'
              '590ce20f1bde7090ef7970686ec6738a'));
      expect(sha256HexPourTest('a' * 63),
          equals('7d3e74a05d7db15bce4ad9ec0658ea98'
              'e3f06eeecf16b4c6fff2da457ddc2f34'));
      expect(sha256HexPourTest('a' * 64),
          equals('ffe054fe7ae0cb6dc65c3af9b61d5209'
              'f439851db43d0ba5997337df154668eb'));
      expect(sha256HexPourTest('a' * 65),
          equals('635361c48bb9eab14198e76ea8ab7f1a'
              '41685d6ad62aa9146d301d4f17eb0ae0'));
      // Message multi-blocs.
      expect(sha256HexPourTest('abc' * 200),
          equals('1318642cb851c27771f76b674b229a3e'
              '49b577f6ed728e2beef0c27c38602d35'));
    });

    test('L2-2.17.b — empreinteDÉTERMINISTE : ordre des clés indifférent', () {
      final m1 = <String, dynamic>{'a': 1, 'b': 2, 'c': <String, dynamic>{'x': 1, 'y': 2}};
      final m2 = <String, dynamic>{'c': <String, dynamic>{'y': 2, 'x': 1}, 'b': 2, 'a': 1};
      expect(empreinteDe(m1), equals(empreinteDe(m2)),
          reason: 'La canonisation trie les clés : deux maps de même contenu, '
              'd\'ordre d\'insertion différent, doivent produire la même empreinte.');
      expect(empreinteDe(m1).length, equals(64));
    });

    test('L2-2.17.c — un contenu différent produit une empreinte DIFFÉRENTE',
        () {
      final m1 = <String, dynamic>{'a': 1};
      final m2 = <String, dynamic>{'a': 2};
      expect(empreinteDe(m1), isNot(equals(empreinteDe(m2))));
    });

    test('L2-2.17.d — integre() est vrai sur un instantané intact', () {
      final a = _instantane();
      expect(a.integre(), isTrue);
      expect(a.empreinte.length, equals(64));
    });

    test('L2-2.17.e — integre() est vrai APRÈS aller-retour de sérialisation',
        () {
      final a = _instantane();
      final b = InstantaneT0.fromJson(a.toJson());
      expect(b.integre(), isTrue,
          reason: 'L\'empreinte calculée avant écriture doit rester vérifiable '
              'après relecture : c\'est tout CE4.');
      expect(b.empreinte, equals(a.empreinte));
    });

    test('L2-2.17.f — l\'ordre des listes de bruts n\'affecte pas l\'empreinte',
        () {
      final a = _instantane();
      final inverse = InstantaneT0(
        id: a.id,
        cleCourse: a.cleCourse,
        cleIdentite: a.cleIdentite,
        empreinte: a.empreinte,
        instantT0: a.instantT0,
        heureDepart: a.heureDepart,
        discipline: a.discipline,
        disciplineNormalisee: a.disciplineNormalisee,
        champ: a.champ,
        arriveeGroupes: a.arriveeGroupes,
        arriveeDefinitive: a.arriveeDefinitive,
        statutCourse: a.statutCourse,
        versionMoteur: a.versionMoteur,
        versionSchema: a.versionSchema,
        parametres: a.parametres,
        bruts: a.bruts.reversed.toList(),
        normalises: a.normalises.reversed.toList(),
        scoreNormaliseClampe: 0,
      );
      expect(inverse.calculerEmpreinte(), equals(a.empreinte),
          reason: 'Les bruts sont triés par numéro dans la vue canonique.');
    });
  });

  // ─────────────────────────────────────────────────────────────────────────
  group('L2-2.18 — CE5 : refus d\'un instantané corrompu', () {
    test('L2-2.18.a — un score altéré est DÉTECTÉ', () {
      final a = _instantane();
      final altere = InstantaneT0(
        id: a.id,
        cleCourse: a.cleCourse,
        cleIdentite: a.cleIdentite,
        empreinte: a.empreinte, // empreinte d'origine, contenu modifié
        instantT0: a.instantT0,
        heureDepart: a.heureDepart,
        discipline: a.discipline,
        disciplineNormalisee: a.disciplineNormalisee,
        champ: a.champ,
        arriveeGroupes: a.arriveeGroupes,
        arriveeDefinitive: a.arriveeDefinitive,
        statutCourse: a.statutCourse,
        versionMoteur: a.versionMoteur,
        versionSchema: a.versionSchema,
        parametres: a.parametres,
        bruts: <ScoreBrutT0>[
          ScoreBrutT0(
            numero: '1',
            scoreBrut: 91.5, // +0.5
            criteres: a.bruts.first.criteres,
          ),
          a.bruts[1],
        ],
        normalises: a.normalises,
        scoreNormaliseClampe: 0,
      );
      expect(altere.integre(), isFalse,
          reason: 'Une altération de +0.5 sur un seul brut doit être détectée.');
    });

    test('L2-2.18.b — un critère altéré est DÉTECTÉ', () {
      final a = _instantane();
      final c = a.bruts.first.criteres;
      final altere = InstantaneT0(
        id: a.id,
        cleCourse: a.cleCourse,
        cleIdentite: a.cleIdentite,
        empreinte: a.empreinte,
        instantT0: a.instantT0,
        heureDepart: a.heureDepart,
        discipline: a.discipline,
        disciplineNormalisee: a.disciplineNormalisee,
        champ: a.champ,
        arriveeGroupes: a.arriveeGroupes,
        arriveeDefinitive: a.arriveeDefinitive,
        statutCourse: a.statutCourse,
        versionMoteur: a.versionMoteur,
        versionSchema: a.versionSchema,
        parametres: a.parametres,
        bruts: <ScoreBrutT0>[
          ScoreBrutT0(
            numero: '1',
            scoreBrut: a.bruts.first.scoreBrut,
            criteres: ScoresCriteres(
              forme: c.forme, gains: c.gains, record: c.record, cote: c.cote,
              constance: c.constance, victoires: c.victoires,
              discipline: c.discipline, distSpec: c.distSpec,
              jockey: c.jockey, repos: c.repos, hippo: c.hippo,
              entraineur: c.entraineur, elo: c.elo, terrain: c.terrain,
              divergence: c.divergence, poidsRel: c.poidsRel,
              progression: c.progression, mouvCote: c.mouvCote,
              placeDepart: 53.0001, // altération d'un seul critère
            ),
          ),
          a.bruts[1],
        ],
        normalises: a.normalises,
        scoreNormaliseClampe: 0,
      );
      expect(altere.integre(), isFalse);
    });

    test('L2-2.18.c — un POIDS altéré est DÉTECTÉ', () {
      final a = _instantane();
      final pe = Map<String, double>.from(a.parametres.poidsEffectifs);
      pe['forme'] = 0.0600001;
      final altere = InstantaneT0(
        id: a.id,
        cleCourse: a.cleCourse,
        cleIdentite: a.cleIdentite,
        empreinte: a.empreinte,
        instantT0: a.instantT0,
        heureDepart: a.heureDepart,
        discipline: a.discipline,
        disciplineNormalisee: a.disciplineNormalisee,
        champ: a.champ,
        arriveeGroupes: a.arriveeGroupes,
        arriveeDefinitive: a.arriveeDefinitive,
        statutCourse: a.statutCourse,
        versionMoteur: a.versionMoteur,
        versionSchema: a.versionSchema,
        parametres: ParametresFigesT0(
          poidsEffectifs: pe,
          poidsComplets: a.parametres.poidsComplets,
          calibration: a.parametres.calibration,
          minS: a.parametres.minS,
          maxS: a.parametres.maxS,
          rangeS: a.parametres.rangeS,
          ratioNorme: a.parametres.ratioNorme,
          normalisationEffectuee: a.parametres.normalisationEffectuee,
          motifSortie: a.parametres.motifSortie,
        ),
        bruts: a.bruts,
        normalises: a.normalises,
        scoreNormaliseClampe: 0,
      );
      expect(altere.integre(), isFalse,
          reason: 'Un poids effectif altéré de 1e-7 doit être détecté : les '
              'poids conditionnent la reproductibilité.');
    });

    test('L2-2.18.d — un CHAMP altéré est DÉTECTÉ', () {
      final a = _instantane();
      final altere = InstantaneT0(
        id: a.id,
        cleCourse: a.cleCourse,
        cleIdentite: a.cleIdentite,
        empreinte: a.empreinte,
        instantT0: a.instantT0,
        heureDepart: a.heureDepart,
        discipline: a.discipline,
        disciplineNormalisee: a.disciplineNormalisee,
        champ: const ChampT0(
          numerosAnalyses: <String>['1'], // partant retiré
          nombrePartants: 1,
          numerosNonPartants: <String>['7'],
        ),
        arriveeGroupes: a.arriveeGroupes,
        arriveeDefinitive: a.arriveeDefinitive,
        statutCourse: a.statutCourse,
        versionMoteur: a.versionMoteur,
        versionSchema: a.versionSchema,
        parametres: a.parametres,
        bruts: a.bruts,
        normalises: a.normalises,
        scoreNormaliseClampe: 0,
      );
      expect(altere.integre(), isFalse);
    });
  });

  // ─────────────────────────────────────────────────────────────────────────
  group('L2-2.6 (partie identité de course) — conformité à la production', () {
    test('L2-2.6.i — cas nominal : identique à cleCourseMouvements', () {
      // `cleCourseMouvements` est l'ACCÈS À LA CLÉ DE PRODUCTION
      // (`@visibleForTesting`, ia_pronostic_engine.dart:1188) : le test ne
      // réimplémente donc pas le format, il le compare.
      final c = _course();
      expect(cleCourseCanonique(c), equals(IaPronosticEngine.cleCourseMouvements(c)));
      expect(cleCourseCanonique(c), equals('R2C3_22112026'));
    });

    test('L2-2.6.j — plusieurs réunions/courses, même convention', () {
      for (final cas in <List<Object>>[
        <Object>['R1C1', 1, '01012026', 'R1C1_01012026'],
        <Object>['R5C12', 12, '31122026', 'R5C12_31122026'],
        <Object>['R12C7', 7, '05062026', 'R12C7_05062026'],
      ]) {
        final c = _course(
          anchor: cas[0] as String,
          numCourse: cas[1] as int,
          dateStr: cas[2] as String,
        );
        expect(cleCourseCanonique(c), equals(cas[3] as String));
        expect(cleCourseCanonique(c),
            equals(IaPronosticEngine.cleCourseMouvements(c)),
            reason: 'Aucune divergence sur les cas nominaux.');
      }
    });

    test('L2-2.6.k — ancre inexploitable : clé vide, aucune invention', () {
      // La production rend '' : on ne fabrique pas « R1 » par défaut, car ce
      // serait une clé désignant une AUTRE réunion.
      // ⚠️ `' R2C3 '` n'est PAS dans cette liste : après `trim` cette ancre est
      //    VALIDE (cf. L2-2.6.m). L'inclure ici aurait rendu le test faux.
      for (final ancre in <String>['', 'C3', 'R2', 'R2C', 'r2c3', 'R0C3', 'R2C3X', 'R-1C3']) {
        final c = _course(anchor: ancre);
        expect(cleCourseCanonique(c), equals(''),
            reason: 'Ancre « $ancre » : aucune clé ne doit être inventée.');
        expect(cleCourseCanonique(c),
            equals(IaPronosticEngine.cleCourseMouvements(c)),
            reason: 'Ancre « $ancre » : conformité à la production exigée.');
      }
    });

    test('L2-2.6.l — DIVERGENCE DÉLIBÉRÉE : date absente ou mal formée', () {
      // La production retombe sur la DATE DU JOUR (`_dateDuJourDdmmyyyy`),
      // donc la clé change au passage de minuit. Une identité T₀ ne peut pas
      // dépendre de l'horloge : on REFUSE la capture.
      // Preuve que la production, elle, rend bien une clé non vide dans ce
      // cas : la divergence est donc RÉELLE et non théorique.
      final sansDate = _course(dateStr: '');
      expect(IaPronosticEngine.cleCourseMouvements(sansDate), isNotEmpty,
          reason: 'Constat de la production : repli sur la date du jour.');
      expect(cleCourseCanonique(sansDate), equals(''),
          reason: 'Refus délibéré : une identité d\'instantané ne peut pas '
              'dépendre de l\'horloge, sinon l\'idempotence casse à minuit.');

      for (final mauvaise in <String>['2211202', '221120266', 'abc', '22/11/26']) {
        final c = _course(dateStr: mauvaise);
        expect(cleCourseCanonique(c), equals(''),
            reason: 'Date « $mauvaise » refusée.');
      }
    });

    test('L2-2.6.m — ancre avec espaces : trimée comme en production', () {
      final c = _course(anchor: '  R2C3  ');
      expect(cleCourseCanonique(c),
          equals(IaPronosticEngine.cleCourseMouvements(c)),
          reason: 'La production trime l\'ancre : on doit faire de même.');
    });
  });

  // ─────────────────────────────────────────────────────────────────────────
  group('Intégrité du modèle — propriétés structurelles', () {
    test('idDepuisEmpreinte rend 32 caractères, préfixe de l\'empreinte', () {
      final a = _instantane();
      final id = idDepuisEmpreinte(a.empreinte);
      expect(id.length, equals(32));
      expect(id, equals(a.empreinte.substring(0, 32)));
    });

    test('toString ne prétend rien de plus que l\'état mesuré', () {
      final s = _instantane().toString();
      expect(s, contains('R2C3_22112026'));
      expect(s, contains('2 partants'));
      expect(s, contains('normalisation=1'));
    });
  });
}
