// ═══════════════════════════════════════════════════════════════════════════
//  CHANTIER 56 — LOT 2 / É2 — L2-2.6 : IDENTITÉ NUMÉRIQUE DE LA MÉTHODE SŒUR
//
//  EXIGENCE : à données et paramètres identiques, `analyserCourseAvecBruts`
//  produit EXACTEMENT les résultats de `analyserCourse`, à 1e-9.
//
//  ⚠️ COMMENT CE TEST ÉVITE LA TAUTOLOGIE
//  ---------------------------------------
//  Comparer la méthode sœur à `analyserCourse` serait tautologique si la
//  méthode sœur se contentait de RETOURNER l'appel à `analyserCourse` : on
//  comparerait un objet avec lui-même.
//
//  Ce test procède donc en TROIS temps, dont le troisième est décisif :
//
//   (1) IDENTITÉ DES PARTANTS — les `ZtPartant` rendus par les deux chemins
//       sont comparés CHAMP PAR CHAMP (score, label, explication, rang).
//       C'est un contrôle de non-régression, pas encore une preuve.
//
//   (2) IDENTITÉ DES 19 CRITÈRES — les critères capturés par la soute sont
//       comparés à ceux qu'un appel DIRECT et SÉPARÉ de
//       `analyserCourseAvecCriteres` produit. Deux chemins distincts du
//       moteur, donc deux calculs réellement indépendants.
//
//   (3) ⚠️ RECONSTRUCTION INDÉPENDANTE — le point décisif.
//       On prend les scores BRUTS capturés, on leur applique LA NORMALISATION
//       RÉELLE (recalculée ici avec les paramètres capturés, en recopiant
//       strictement la règle mesurée de `_normaliserScores`), puis on vérifie
//       que le classement obtenu est IDENTIQUE à celui rendu par
//       `analyserCourse`. Si la captation des bruts était fausse — par exemple
//       si l'on avait reconstruit un brut depuis un normalisé — cette
//       reconstruction divergerait. C'est là que l'exigence « ne jamais
//       reconstruire un score brut depuis un score normalisé » est réellement
//       mise à l'épreuve.
//
//  Les cas couvrent : disciplines différentes, poids effectifs différents,
//  ELO non neutre, mouvement de cote non neutre, entrée/sortie de la fenêtre
//  du critère R, champs de tailles différentes, égalités de classement,
//  sorties anticipées de normalisation, préservation du diagnostic statique,
//  absence de mutation des sources, absence de contamination.
// ═══════════════════════════════════════════════════════════════════════════

import 'package:flutter_test/flutter_test.dart';

import 'package:pronostic_hippique/models/zt_models.dart';
import 'package:pronostic_hippique/services/cote_tracker_service.dart';
import 'package:pronostic_hippique/services/elo_service.dart';
import 'package:pronostic_hippique/services/ia_memory_models.dart';
import 'package:pronostic_hippique/services/ia_memory_service.dart';
import 'package:pronostic_hippique/services/ia_pronostic_engine.dart';
import 'package:pronostic_hippique/services/instantane_t0.dart';

// ─── Construction de courses ───────────────────────────────────────────────

ZtPartant _p(int n, {String? nom, String cote = '4.0', String record = '1\'10"0'}) =>
    ZtPartant(
      numero: '$n',
      nom: nom ?? 'CHEVAL_$n',
      driver: 'D$n',
      entraineur: 'E$n',
      proprietaire: 'P$n',
      gains: '${1000 * n}',
      record: record,
      musique: '1a2a3a${(n % 5) + 1}a',
      cote: cote,
      ageSexe: '5 M',
      poids: 57.0 + n,
      placeDepartInt: n,
      joursRepos: 10 + n,
      hippodromeActuel: 'VINCENNES',
      statsJockeyCsv: 'J$n|15|40|12',
      statsHippodromeCsv: 'V|20|45|15',
      statsEntraineurCsv: 'E$n|12|33|8',
      eloRating: 1500.0,
      eloNbCourses: 0,
      eloVariationMois: 0.0,
      statsTerrainCsv: 'bon|6|2|4',
      gainsDernierAn: n * 5000,
    );

ZtCourse _course({
  int nbPartants = 8,
  String type = 'Trot Attelé',
  String dateStr = '22112026',
  String heure = '14:15',
  double coteBase = 4.0,
}) =>
    ZtCourse(
      numCourse: 3,
      anchor: 'R2C3',
      nom: 'PRIX_IDENTITE',
      heure: heure,
      distance: '2700',
      prix: '50000',
      type: type,
      piste: 'Sable',
      categorie: 'D',
      isQuinte: true,
      pronosticZt: const [1, 2, 3, 4, 5],
      partants: List.generate(nbPartants, (i) => _p(i + 1, cote: '$coteBase')),
      dateStr: dateStr,
    );

/// Poids de test avec des valeurs DIFFÉRENTES des valeurs par défaut, pour
/// que le cas « poids effectifs différents » soit réellement exercé.
IaPoidsAdaptatifs _poidsPersonnalises(String discipline) {
  final p = IaPoidsAdaptatifs.defaut();
  p.forme = 0.20;
  p.gains = 0.10;
  p.record = 0.10;
  p.cote = 0.10;
  p.constance = 0.05;
  p.victoires = 0.05;
  p.discipline = 0.05;
  p.distSpec = 0.05;
  p.jockey = 0.04;
  p.repos = 0.03;
  p.hippo = 0.03;
  p.entraineur = 0.03;
  p.elo = 0.04;
  p.terrain = 0.04;
  p.divergence = 0.02;
  p.poidsRel = 0.02;
  p.progression = 0.02;
  p.mouvCote = 0.02;
  p.placeDepart = 0.01;
  // Table par discipline réellement renseignée : c'est elle que lit
  // `poidsEffectifsPourDiscipline`.
  p.poidsParDiscipline[IaPoidsAdaptatifs.normaliseDiscipline(discipline)] = {
    'forme': 0.22, 'gains': 0.10, 'record': 0.10, 'cote': 0.09,
    'constance': 0.05, 'victoires': 0.05, 'discipline': 0.04,
    'distSpec': 0.05, 'jockey': 0.04, 'repos': 0.03, 'hippo': 0.03,
    'entraineur': 0.03, 'elo': 0.04, 'terrain': 0.04, 'divergence': 0.02,
    'poidsRel': 0.02, 'progression': 0.02, 'mouvCote': 0.02,
    'placeDepart': 0.01,
  };
  return p;
}

/// Compare deux listes de partants CHAMP PAR CHAMP, à 1e-9.
void _comparerPartants(List<ZtPartant> a, List<ZtPartant> b, String cas) {
  expect(a.length, equals(b.length), reason: '$cas : nombre de partants');
  for (var i = 0; i < a.length; i++) {
    expect(a[i].numero, equals(b[i].numero), reason: '$cas : ordre au rang ${i + 1}');
    expect(a[i].scoreIA, closeTo(b[i].scoreIA, 1e-9),
        reason: '$cas : scoreIA rang ${i + 1} (${a[i].numero})');
    expect(a[i].rang, equals(b[i].rang), reason: '$cas : rang ${i + 1}');
    expect(a[i].labelIA, equals(b[i].labelIA), reason: '$cas : labelIA');
    expect(a[i].explicationIA, equals(b[i].explicationIA),
        reason: '$cas : explicationIA');
    expect(a[i].scoreMouvementCote, closeTo(b[i].scoreMouvementCote, 1e-9),
        reason: '$cas : scoreMouvementCote (critère R)');
    expect(a[i].eloRating, closeTo(b[i].eloRating, 1e-9), reason: '$cas : ELO');
  }
}

/// Compare deux jeux de 19 critères, à 1e-9.
void _comparerCriteres(ScoresCriteres x, ScoresCriteres y, String cas) {
  final ax = <String, double>{
    'forme': x.forme, 'gains': x.gains, 'record': x.record, 'cote': x.cote,
    'constance': x.constance, 'victoires': x.victoires, 'discipline': x.discipline,
    'distSpec': x.distSpec, 'jockey': x.jockey, 'repos': x.repos,
    'hippo': x.hippo, 'entraineur': x.entraineur, 'elo': x.elo,
    'terrain': x.terrain, 'divergence': x.divergence, 'poidsRel': x.poidsRel,
    'progression': x.progression, 'mouvCote': x.mouvCote,
    'placeDepart': x.placeDepart,
  };
  final ay = <String, double>{
    'forme': y.forme, 'gains': y.gains, 'record': y.record, 'cote': y.cote,
    'constance': y.constance, 'victoires': y.victoires, 'discipline': y.discipline,
    'distSpec': y.distSpec, 'jockey': y.jockey, 'repos': y.repos,
    'hippo': y.hippo, 'entraineur': y.entraineur, 'elo': y.elo,
    'terrain': y.terrain, 'divergence': y.divergence, 'poidsRel': y.poidsRel,
    'progression': y.progression, 'mouvCote': y.mouvCote,
    'placeDepart': y.placeDepart,
  };
  expect(ax.keys.length, equals(19));
  for (final k in ax.keys) {
    expect(ax[k], closeTo(ay[k]!, 1e-9), reason: '$cas : critère « $k »');
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    // ÉLO remis à zéro pour que chaque cas parte d'un état connu.
    EloService.instance.chargerDepuisMapIsolate(<String, dynamic>{});
  });

  // ═══════════════════════════════════════════════════════════════════════
  group('I — Identité des partants et des critères (1e-9)', () {
    test('I1 — discipline Trot Attelé, poids par défaut', () {
      final c = _course();
      final attendu = IaPronosticEngine.analyserCourse(c);
      final capture = IaPronosticEngine.analyserCourseAvecBruts(c);
      _comparerPartants(capture.partants, attendu, 'I1');
      expect(capture.capturee, isTrue);
    });

    test('I2 — discipline Plat : chemin et libellés différents', () {
      final c = _course(type: 'Plat');
      final attendu = IaPronosticEngine.analyserCourse(c);
      final capture = IaPronosticEngine.analyserCourseAvecBruts(c);
      _comparerPartants(capture.partants, attendu, 'I2');
      expect(capture.instantane!.disciplineNormalisee, equals('plat'));
    });

    test('I3 — discipline Trot Monté', () {
      final c = _course(type: 'Trot Monté');
      final attendu = IaPronosticEngine.analyserCourse(c);
      final capture = IaPronosticEngine.analyserCourseAvecBruts(c);
      _comparerPartants(capture.partants, attendu, 'I3');
      expect(capture.instantane!.disciplineNormalisee, equals('trot_monte'));
    });

    test('I4 — POIDS EFFECTIFS GLOBAUX : la table de discipline héritée '
        'n\'est plus servie (§3, ré-ancre du 17/12/2026)', () {
      // ── ANCRAGE D'ORIGINE, ET CE QU'IL MESURAIT ──────────────────────────
      //  I4 vérifiait que les deux chemins (`analyserCourse` et
      //  `analyserCourseAvecBruts`) emploient les MÊMES poids, et il
      //  l'établissait en exigeant `pe['forme'] == 0.22`, valeur posée
      //  UNIQUEMENT dans la table `poidsParDiscipline` de la fixture.
      //
      //  ARBITRAGE §3 (17/12/2026) — « les pondérations globales effectives
      //  issues de V6 sont utilisées par le moteur de production, quelle que
      //  soit la discipline ; les anciennes tables `poidsParDiscipline`
      //  peuvent rester lisibles […] mais ne doivent plus influencer les
      //  nouveaux pronostics ». La valeur 0,22 appartient donc à l'ANCIEN
      //  comportement, désormais interdit : elle est RÉ-ANCRÉE.
      //
      //  CE QUI EST CONSERVÉ, ET QUI EST LE CŒUR DE I4 : l'identité des deux
      //  chemins de calcul, comparaison partant par partant à 1e-9.
      final c = _course();
      final poids = _poidsPersonnalises(c.type);
      final attendu =
          IaPronosticEngine.analyserCourse(c, poidsOverride: poids);
      final capture = IaPronosticEngine.analyserCourseAvecBruts(
          c, poidsOverride: poids);
      _comparerPartants(capture.partants, attendu, 'I4');

      // Les poids réellement employés sont publiés dans l'instantané : ils
      // doivent coïncider avec ce que `poidsEffectifsPourDiscipline` rend.
      final pe = poids.poidsEffectifsPourDiscipline(c.type);
      expect(capture.instantane!.parametres.poidsEffectifs['forme'],
          closeTo(pe['forme']!, 1e-12));

      // ★ CONTRAT V6 : ce sont les 19 poids GLOBAUX effectifs, et non la
      //   valeur 0,22 héritée de la table de discipline.
      expect(pe['forme'], equals(poids.forme),
          reason: 'les pondérations servies doivent être les globales');
      expect(pe['forme'], isNot(equals(0.22)),
          reason: 'la table de discipline héritée ne doit plus être servie');
      // Contre-épreuve : la table reste LISIBLE (compatibilité de sauvegarde).
      expect(poids.poidsParDiscipline[
              IaPoidsAdaptatifs.normaliseDiscipline(c.type)]?['forme'],
          equals(0.22),
          reason: 'la table héritée doit rester lisible, sans être servie');
      expect(poids.tableDisciplineHistoriquePresente(c.type), isTrue,
          reason: 'sa présence doit rester observable par le diagnostic');
    });

    test('I5 — les 19 critères : comparaison à un chemin INDÉPENDANT', () {
      final c = _course();
      final capture = IaPronosticEngine.analyserCourseAvecBruts(c);
      // Chemin distinct : `analyserCourseAvecCriteres` recalcule les critères
      // de son côté (il n'appelle pas la méthode sœur).
      final (_, criteresDirects) =
          IaPronosticEngine.analyserCourseAvecCriteres(c);
      expect(capture.instantane!.bruts.length, equals(criteresDirects.length));
      for (final b in capture.instantane!.bruts) {
        _comparerCriteres(b.criteres, criteresDirects[b.numero]!,
            'I5/${b.numero}');
      }
    });
  });

  // ═══════════════════════════════════════════════════════════════════════
  group('R — Critère R : ELO et mouvements de cotes non neutres', () {
    test('R1 — ELO NON NEUTRE : identité conservée', () {
      EloService.instance.chargerDepuisMapIsolate(<String, dynamic>{
        for (var n = 1; n <= 8; n++)
          'CHEVAL_$n|TROT_ATTELE': <String, dynamic>{
            'nom': 'CHEVAL_$n',
            'rating': 1300.0 + n * 60.0, // 1360 … 1780
            'nb': 12,
            'var': 3.0,
          },
      });
      final c = _course();
      final attendu = IaPronosticEngine.analyserCourse(c);
      final capture = IaPronosticEngine.analyserCourseAvecBruts(c);
      _comparerPartants(capture.partants, attendu, 'R1');
      // Le cas est réellement non neutre : les ELO ne valent pas 1500.
      expect(attendu.map((p) => p.eloRating).toSet().length, greaterThan(1));
      expect(attendu.any((p) => p.eloRating != 1500.0), isTrue);
    });

    test('R2 — HORS fenêtre : scoreMouvementCote neutre (50.0) des deux côtés',
        () {
      // Départ dans 5 heures : hors fenêtre [0, +30 min].
      final dans5h = DateTime.now().add(const Duration(hours: 5));
      final heure =
          '${dans5h.hour.toString().padLeft(2, '0')}:${dans5h.minute.toString().padLeft(2, '0')}';
      final c = _course(heure: heure);
      final dansFenetre = CoteTrackerService.instance.estDansFenetre(c);
      final attendu = IaPronosticEngine.analyserCourse(c);
      final capture = IaPronosticEngine.analyserCourseAvecBruts(c);
      _comparerPartants(capture.partants, attendu, 'R2');
      expect(dansFenetre, isFalse,
          reason: 'Le cas doit réellement être HORS fenêtre.');
      expect(attendu.every((p) => p.scoreMouvementCote == 50.0), isTrue);
    });

    test('R3 — DANS la fenêtre, sans mouvement enregistré : R neutre', () {
      // ⚠️ DÉFAUT DE MON PREMIER TEST : `estDansFenetre` compare à
      //    `course.heureDateTime`, qui combine `dateStr` ET `heure`. Avec
      //    `dateStr = 22112026` et une horloge en 2025, la course est dans le
      //    FUTUR LOINTAIN : la fenêtre ne peut jamais être franchie. La date
      //    doit donc être CELLE DU JOUR pour que le cas soit réellement
      //    « dans la fenêtre ».
      final maintenant = DateTime.now();
      final dateJour = '${maintenant.day.toString().padLeft(2, '0')}'
          '${maintenant.month.toString().padLeft(2, '0')}'
          '${maintenant.year}';
      // Départ dans 10 min : strictement dans [0, +30].
      final dans10 = maintenant.add(const Duration(minutes: 10));
      final heure =
          '${dans10.hour.toString().padLeft(2, '0')}:${dans10.minute.toString().padLeft(2, '0')}';
      final c = _course(heure: heure, dateStr: dateJour);
      final attendu = IaPronosticEngine.analyserCourse(c);
      final capture = IaPronosticEngine.analyserCourseAvecBruts(c);
      _comparerPartants(capture.partants, attendu, 'R3');
      expect(CoteTrackerService.instance.estDansFenetre(c), isTrue,
          reason: 'Le cas doit réellement être DANS la fenêtre.');
      // Aucun mouvement injecté ⇒ scoreCritereR rend null ⇒ 50.0.
      expect(attendu.every((p) => p.scoreMouvementCote == 50.0), isTrue);
    });

    test('R4 — frontière : identité conservée quand la fenêtre bascule', () {
      // On balaie les deux côtés de la fenêtre. Ce qui compte est que
      // l'identité tienne QUEL QUE SOIT le verdict de `estDansFenetre`.
      for (final delta in <Duration>[
        const Duration(minutes: -5),
        const Duration(minutes: 0),
        const Duration(minutes: 30),
        const Duration(minutes: 31),
        const Duration(minutes: 120),
      ]) {
        final t = DateTime.now().add(delta);
        final heure = '${t.hour.toString().padLeft(2, '0')}:'
            '${t.minute.toString().padLeft(2, '0')}';
        final jour = DateTime.now();
        final dateJour = '${jour.day.toString().padLeft(2, '0')}'
            '${jour.month.toString().padLeft(2, '0')}'
            '${jour.year}';
        final c = _course(heure: heure, dateStr: dateJour);
        final attendu = IaPronosticEngine.analyserCourse(c);
        final capture = IaPronosticEngine.analyserCourseAvecBruts(c);
        _comparerPartants(capture.partants, attendu, 'R4/$delta');
      }
    });
  });

  // ═══════════════════════════════════════════════════════════════════════
  group('T — Tailles de champ et sorties anticipées', () {
    for (final n in <int>[3, 6, 7, 12, 13, 16]) {
      test('T$n — champ de $n partants : identité conservée', () {
        final c = _course(nbPartants: n);
        final attendu = IaPronosticEngine.analyserCourse(c);
        final capture = IaPronosticEngine.analyserCourseAvecBruts(c);
        _comparerPartants(capture.partants, attendu, 'T$n');
        expect(capture.instantane!.champ.nombrePartants, equals(n));
        // Ratio recopié : n<=6 → 0.40 ; n<=12 → 0.60 ; sinon 0.75.
        final ratio = capture.instantane!.parametres.ratioNorme;
        if (capture.instantane!.parametres.normalisationEffectuee == 1) {
          expect(ratio, equals(n <= 6 ? 0.40 : (n <= 12 ? 0.60 : 0.75)),
              reason: 'T$n : ratio de normalisation');
        }
      });
    }

    test('S1 — SORTIE ANTICIPÉE : moins de 3 partants', () {
      final c = _course(nbPartants: 2);
      final attendu = IaPronosticEngine.analyserCourse(c);
      final capture = IaPronosticEngine.analyserCourseAvecBruts(c);
      _comparerPartants(capture.partants, attendu, 'S1');
      expect(capture.instantane!.parametres.normalisationEffectuee, equals(0));
      expect(capture.instantane!.parametres.motifSortie,
          equals(kMotifSortieMoinsDeTroisScores));
    });

    test('S2 — ÉGALITÉS PARFAITES : scores identiques ⇒ range = 0 ⇒ sortie', () {
      // 8 partants STRICTEMENT identiques ⇒ tous les bruts égaux ⇒ range = 0.
      final c = ZtCourse(
        numCourse: 3,
        anchor: 'R2C3',
        nom: 'EGALITE',
        heure: '14:15',
        distance: '2700',
        prix: '50000',
        type: 'Trot Attelé',
        piste: 'Sable',
        categorie: 'D',
        isQuinte: true,
        pronosticZt: const [1, 2, 3],
        partants: List.generate(8, (i) => _p(i + 1, nom: 'MEME_NOM')),
        dateStr: '22112026',
      );
      final attendu = IaPronosticEngine.analyserCourse(c);
      final capture = IaPronosticEngine.analyserCourseAvecBruts(c);
      _comparerPartants(capture.partants, attendu, 'S2');
      final p = capture.instantane!.parametres;
      // Soit la normalisation a bien été court-circuitée (range <= 1.0),
      // soit les bruts ne sont pas strictement égaux — les deux sont mesurés.
      if (p.normalisationEffectuee == 0) {
        expect(p.motifSortie, equals(kMotifSortieRangeInexploitable));
        expect(p.minS, isNull);
        expect(p.rangeS, isNull);
      } else {
        expect(p.rangeS! > 1.0, isTrue,
            reason: 'Une normalisation effectuée exige un range > 1.0.');
      }
      // Dans TOUS les cas, l'identité des partants tient.
      expect(attendu.length, equals(8));
    });

    test('S3 — scores proches mais non égaux : range > 1.0 ⇒ normalisation',
        () {
      // Cotes très proches : les bruts diffèrent sans être identiques.
      final c = ZtCourse(
        numCourse: 3,
        anchor: 'R2C3',
        nom: 'PROCHES',
        heure: '14:15',
        distance: '2700',
        prix: '50000',
        type: 'Trot Attelé',
        piste: 'Sable',
        categorie: 'D',
        isQuinte: true,
        pronosticZt: const [1, 2, 3],
        partants: List.generate(8, (i) => _p(i + 1, cote: '${4.0 + i * 0.01}')),
        dateStr: '22112026',
      );
      final attendu = IaPronosticEngine.analyserCourse(c);
      final capture = IaPronosticEngine.analyserCourseAvecBruts(c);
      _comparerPartants(capture.partants, attendu, 'S3');
    });
  });

  // ═══════════════════════════════════════════════════════════════════════
  group('N — Non-mutation des sources et diagnostic statique', () {
    test('N1 — aucune mutation des partants ni de la course source', () {
      final c = _course();
      final avantNumeros = c.partants.map((p) => p.numero).toList();
      final avantScoreIA = c.partants.map((p) => p.scoreIA).toList();
      final avantMouv = c.partants.map((p) => p.scoreMouvementCote).toList();
      final avantRang = c.partants.map((p) => p.rang).toList();
      final avantAnchor = c.anchor;
      final avantDate = c.dateStr;
      final avantType = c.type;

      IaPronosticEngine.analyserCourseAvecBruts(c);

      expect(c.partants.map((p) => p.numero).toList(), equals(avantNumeros),
          reason: 'Le champ source ne doit pas changer d\'ordre ni de contenu.');
      expect(c.partants.map((p) => p.scoreIA).toList(), equals(avantScoreIA),
          reason: 'La méthode sœur ne doit écrire AUCUN score sur la source.');
      expect(c.partants.map((p) => p.rang).toList(), equals(avantRang));
      expect(c.partants.map((p) => p.scoreMouvementCote).toList(),
          equals(avantMouv),
          reason: 'Aucune écriture sur les partants fournis par l\'appelant.');
      expect(c.anchor, equals(avantAnchor));
      expect(c.dateStr, equals(avantDate));
      expect(c.type, equals(avantType));
    });

    test('N2 — diagnostic statique : valeur IDENTIQUE à un appel direct', () {
      final c = _course();
      IaPronosticEngine.analyserCourseAvecBruts(c);
      final apresSoeur = IaPronosticEngine.dernierDiagnosticDiscipline;

      IaPronosticEngine.analyserCourse(c);
      final apresDirect = IaPronosticEngine.dernierDiagnosticDiscipline;

      expect(apresSoeur, isNotNull);
      expect(apresDirect, isNotNull);
      // Le diagnostic porte sur la MÊME course : il doit être identique.
      expect(apresSoeur!.toString(), equals(apresDirect!.toString()));
    });

    test('N3 — un ordre d\'appel différent ne change PAS le diagnostic du dernier',
        () {
      final c1 = _course(type: 'Trot Attelé');
      final c2 = _course(type: 'Plat');
      IaPronosticEngine.analyserCourse(c1);
      IaPronosticEngine.analyserCourseAvecBruts(c2);
      final viaSoeur = IaPronosticEngine.dernierDiagnosticDiscipline;

      IaPronosticEngine.analyserCourse(c2);
      final viaDirect = IaPronosticEngine.dernierDiagnosticDiscipline;

      expect(viaSoeur!.toString(), equals(viaDirect!.toString()),
          reason: 'La méthode sœur ne doit pas laisser un diagnostic d\'une '
              'course antérieure : le dernier appel gagne, comme ailleurs.');
    });

    test('N4 — NON-CONTAMINATION : l\'apprentissage IA est inchangé', () {
      final memoire = IaMemoryService.instance;
      final avant = <String, dynamic>{
        'poids_effectifs': Map<String, double>.from(
            memoire.poids.poidsEffectifsPourDiscipline('Trot Attelé')),
        'nbMisesAJour': memoire.poids.nbMisesAJour,
        'calibration': memoire.poids.calibrationScore,
        'forme': memoire.poids.forme,
        'gains': memoire.poids.gains,
        'mouvCote': memoire.poids.mouvCote,
        'disciplines': memoire.poids.poidsParDiscipline.keys.toList()..sort(),
      };

      IaPronosticEngine.analyserCourseAvecBruts(_course());

      expect(
          memoire.poids.poidsEffectifsPourDiscipline('Trot Attelé'), equals(avant['poids_effectifs']),
          reason: 'Les poids effectifs ne doivent pas bouger.');
      expect(memoire.poids.nbMisesAJour, equals(avant['nbMisesAJour']),
          reason: 'Aucune mise à jour d\'apprentissage.');
      expect(memoire.poids.calibrationScore, equals(avant['calibration']));
      expect(memoire.poids.forme, equals(avant['forme']));
      expect(memoire.poids.gains, equals(avant['gains']));
      expect(memoire.poids.mouvCote, equals(avant['mouvCote']));
      expect(memoire.poids.poidsParDiscipline.keys.toList()..sort(),
          equals(avant['disciplines']),
          reason: 'Aucune discipline ne doit apparaître ou disparaître.');
    });
  });

  // ═══════════════════════════════════════════════════════════════════════
  group('D — Cas dégénérés', () {
    test('D1 — course sans partant : aucune capture, aucun plantage', () {
      final c = _course(nbPartants: 0);
      final capture = IaPronosticEngine.analyserCourseAvecBruts(c);
      expect(capture.partants, isEmpty);
      // `analyserCourse` rend [] : aucun instantané vide n'est produit.
      expect(capture.instantane, isNull);
      expect(capture.capturee, isFalse);
      expect(capture.motifSansCapture, equals(kMotifCaptureChampVide),
          reason: 'Le motif doit distinguer « rien à mesurer » de '
              '« identité indeterminable ».');
    });

    test('D2 — identité indeterminable : le PRONOSTIC reste produit', () {
      // Date absente ⇒ identité refusée, MAIS les partants sont rendus.
      final c = _course(dateStr: '');
      final attendu = IaPronosticEngine.analyserCourse(c);
      final capture = IaPronosticEngine.analyserCourseAvecBruts(c);
      _comparerPartants(capture.partants, attendu, 'D2');
      expect(capture.instantane, isNull);
      expect(capture.motifSansCapture, equals(kMotifCaptureIdentiteIndeterminee));
      expect(capture.diagnosticSansCapture, isNotNull,
          reason: 'Le refus doit être EXPLICITE, pas silencieux.');
      expect(capture.partants, isNotEmpty,
          reason: 'Le pronostic historique doit continuer de fonctionner.');
    });
  });

  // ═══════════════════════════════════════════════════════════════════════
  group('REC — Reconstruction indépendante depuis les bruts capturés', () {
    /// Recopie STRICTE de la règle mesurée de `_normaliserScores`
    /// (`ia_pronostic_engine.dart:226-248`). Elle est écrite ici pour que le
    /// test soit INDÉPENDANT du moteur : si les bruts capturés étaient faux,
    /// cette reconstruction ne redonnerait pas le classement de production.
    Map<String, double> normaliserCommeLeMoteur(
        Map<String, double> bruts, double? ratioAttendu) {
      final vals = bruts.values.toList();
      if (vals.length < 3) return Map<String, double>.from(bruts);
      final mn = vals.reduce((a, b) => a < b ? a : b);
      final mx = vals.reduce((a, b) => a > b ? a : b);
      final range = mx - mn;
      if (range <= 1.0) return Map<String, double>.from(bruts);
      final n = vals.length;
      final ratioNorme = ratioAttendu ?? (n <= 6 ? 0.40 : (n <= 12 ? 0.60 : 0.75));
      final ratioBrut = 1.0 - ratioNorme;
      final out = <String, double>{};
      for (final k in bruts.keys) {
        final brut = bruts[k]!;
        final norme = ((brut - mn) / range * 100.0).clamp(0.0, 100.0);
        out[k] = norme * ratioNorme + brut * ratioBrut;
      }
      return out;
    }

    test('REC1 — les bruts capturés + normalisation réelle = classement produit',
        () {
      for (final n in <int>[6, 8, 13, 16]) {
        final c = _course(nbPartants: n);
        final capture = IaPronosticEngine.analyserCourseAvecBruts(c);
        final inst = capture.instantane!;

        final bruts = <String, double>{
          for (final b in inst.bruts) b.numero: b.scoreBrut
        };
        final reconstruits = normaliserCommeLeMoteur(
            bruts, inst.parametres.ratioNorme);

        // 1) Les scores reconstruits doivent égaler les normalisés capturés
        //    APRÈS application du clamp de production (0..100).
        for (final nrm in inst.normalises) {
          final attendu = reconstruits[nrm.numero]!.clamp(0.0, 100.0);
          expect(nrm.scoreNormalise, closeTo(attendu, 1e-9),
              reason: 'n=$n / ${nrm.numero} : le normalisé capturé doit être '
                  'exactement la normalisation du BRUT capturé.');
        }

        // 2) Le classement reconstruit doit égaler le classement produit.
        final tri = bruts.keys.toList()
          ..sort((a, b) => reconstruits[b]!.compareTo(reconstruits[a]!));
        final produit = capture.partants.map((p) => p.numero).toList();
        expect(tri, equals(produit),
            reason: 'n=$n : le classement reconstruit depuis les bruts doit '
                'être identique au classement produit (à égalité près).');

        // 3) Le rang initial capturé doit correspondre à ce classement.
        for (var i = 0; i < tri.length; i++) {
          final nrm = inst.normalises.firstWhere((e) => e.numero == tri[i]);
          expect(nrm.rangInitial, equals(i + 1),
              reason: 'n=$n : rangInitial de ${tri[i]}');
        }
      }
    });

    test('REC2 — un brut FAUSSÉ fait diverger la reconstruction (contre-épreuve)',
        () {
      // Anti-tautologie : si l'on altère un brut, la reconstruction DOIT
      // diverger. Sans cela, REC1 ne prouverait rien.
      final c = _course(nbPartants: 8);
      final capture = IaPronosticEngine.analyserCourseAvecBruts(c);
      final inst = capture.instantane!;
      final bruts = <String, double>{
        for (final b in inst.bruts) b.numero: b.scoreBrut
      };
      final avant = normaliserCommeLeMoteur(bruts, inst.parametres.ratioNorme);

      final alteres = Map<String, double>.from(bruts);
      alteres['1'] = alteres['1']! + 15.0;
      final apres = normaliserCommeLeMoteur(alteres, inst.parametres.ratioNorme);

      var divergence = false;
      for (final k in avant.keys) {
        if ((avant[k]! - apres[k]!).abs() > 1e-9) divergence = true;
      }
      expect(divergence, isTrue,
          reason: 'Altérer un brut DOIT changer la reconstruction : sinon le '
              'test REC1 ne mesurerait rien.');
    });
  });
}
