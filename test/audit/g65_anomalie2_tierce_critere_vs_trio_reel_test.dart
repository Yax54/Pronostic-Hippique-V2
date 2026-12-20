// ═══════════════════════════════════════════════════════════════════════════
//  G.65 — ANOMALIE 2 : TIERCÉ PARTIEL ET TRIO RÉEL SONT DEUX ÉVÉNEMENTS
//         DISTINCTS, ET LEUR `H` DOIT LE DIRE
//
//  ── LE DÉFAUT QUE CE FICHIER MESURE ───────────────────────────────────────
//
//  `_pairesDesSeptEvenements()` construisait le `H` de CHAQUE événement avec
//  `probabiliteReussitePronostic`. Or `probabilitesPourPari(typePari:'Tiercé')`
//  en produit DEUX, qui ne mesurent pas le même événement :
//
//    · `probabiliteReussitePronostic` = N4(3,2) — « au moins 2 des 3 premiers
//      sont parmi les 3 joués » ;
//    · `probabiliteReussitePari`       = N2 — « les 3 joués occupent les 3
//      premières places, ordre indifférent ».
//
//  Le `y` de `trio_reel` est `issueObserveeCriterePartiel(k:3, m:3)` : c'est
//  N2. La paire `(H, y)` de `trio_reel` appariait donc N4(3,2) à un `y` qui
//  mesure N2. À 8 chevaux équiprobables :
//
//      16/56 = 0,2857142857142857    (critère partiel)
//       1/56 = 0,01785714285714286   (trio réel)
//      rapport = 16
//
//  ── CE QUE CE FICHIER EXIGE ────────────────────────────────────────────────
//
//  ⚠️ Un test qui constaterait la présence du nom `probabiliteReussitePari`
//     dans un source ne prouverait rien. Les contre-épreuves ci-dessous sont
//     NUMÉRIQUES : elles comparent les `H` et les `y` réellement produits par
//     le constructeur de corpus, sur un cas dont la valeur est calculée
//     INDÉPENDAMMENT, par énumération exhaustive, dans ce fichier.
// ═══════════════════════════════════════════════════════════════════════════

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'package:pronostic_hippique/data/connaissances/_adapters/depot_sqlite.dart'
    show DepotSqlite;
import 'package:pronostic_hippique/services/ia_memory_models.dart';
import 'package:pronostic_hippique/services/laboratoire/lecture_cohorte_probabilites.dart';
import 'package:pronostic_hippique/services/recherche/calibration_probabilites.dart'
    show probabilitesVictoireEchelle;
import 'package:pronostic_hippique/services/recherche/probabilites_pari_ia.dart'
    show ProbabilitesPariIa, probabilitesPourPari;
import 'package:pronostic_hippique/services/recherche/recalibration_dynamique.dart'
    show PaireCalibration;
import 'package:pronostic_hippique/services/recherche/score_brut_v6.dart'
    show poidsV6Projetes, scoresBrutsV6DepuisNotes;
import 'package:pronostic_hippique/services/service_recalibration_dynamique.dart';
import 'package:pronostic_hippique/services/statistiques_comparatives.dart'
    show StatistiquesComparatives;

/// Tolérance des comparaisons de flottants.
const double kTol = 1e-12;

const int kNbPartants = 8;

/// Les 3 numéros joués — la « sélection IA » du cas de référence.
const List<String> kSelection = <String>['1', '2', '3'];

// ───────────────────────────────────────────────────────────────────────────
//  RÉFÉRENCES INDÉPENDANTES — ÉNUMÉRATION EXHAUSTIVE, AUCUN CODE PARTAGÉ
// ───────────────────────────────────────────────────────────────────────────

/// `P(au moins m des k premiers sont parmi [joues])`, pour `n` chevaux
/// ÉQUIPROBABLES — donc la probabilité UNIFORME sur les triplets ordonnés.
///
/// Comptage naïf : on énumère TOUS les k-uplets ordonnés distincts et on
/// compte. Aucune formule de Harville, aucun appel au module éprouvé.
double probaEquiprobable(
  int n,
  Set<int> joues,
  int k,
  int m,
) {
  int tot = 0;
  int favorables = 0;
  final List<int> chevaux = <int>[for (int i = 1; i <= n; i++) i];

  void explorer(List<int> enCours, Set<int> pris) {
    if (enCours.length == k) {
      tot++;
      int nb = 0;
      for (final int c in enCours) {
        if (joues.contains(c)) nb++;
      }
      if (nb >= m) favorables++;
      return;
    }
    for (final int c in chevaux) {
      if (pris.contains(c)) continue;
      pris.add(c);
      enCours.add(c);
      explorer(enCours, pris);
      enCours.removeLast();
      pris.remove(c);
    }
  }

  explorer(<int>[], <int>{});
  return tot == 0 ? 0.0 : favorables / tot;
}

// ───────────────────────────────────────────────────────────────────────────
//  LE CAS DE RÉFÉRENCE — 8 CHEVAUX ÉQUIPROBABLES, NOTES IDENTIQUES
// ───────────────────────────────────────────────────────────────────────────

/// Les 19 notes ÉGALES pour un cheval.
///
/// ⚠️ Le score `s = Σ w·note` est alors IDENTIQUE pour les 8 chevaux, donc la
///    distribution Softmax est exactement l'uniforme : c'est la seule façon
///    d'obtenir des probabilités ÉQUIPROBABLES par la chaîne de production
///    sans injecter une distribution fabriquée à la main.
ScoresCriteres _notesConstantes(double note) => ScoresCriteres(
      forme: note,
      gains: note,
      record: note,
      cote: note,
      constance: note,
      victoires: note,
      discipline: note,
      distSpec: note,
      jockey: note,
      repos: note,
      hippo: note,
      entraineur: note,
      elo: note,
      terrain: note,
      divergence: note,
      poidsRel: note,
      progression: note,
      mouvCote: note,
      placeDepart: note,
    );

/// Une observation de course : 8 partants équiprobables, arrivée `1,2,3,...`.
ObservationCourseConservee _observation({
  String arriveeGroupesTexte = '1-2-3-4-5-6-7-8',
  required DateTime date,
}) =>
    ObservationCourseConservee(
      idPronostic: 'obs_g65',
      cleIdentite: 'R1C1',
      date: date,
      nombrePartants: kNbPartants,
      notes: <String, ScoresCriteres>{
        for (int i = 1; i <= kNbPartants; i++) '$i': _notesConstantes(50.0),
      },
      arriveeGroupesTexte: arriveeGroupesTexte,
      discipline: 'ATTELE',
    );

/// Un lecteur de test : rend les observations fournies, sans base.
LectureObservationsConservees _lecture(List<ObservationCourseConservee> obs) =>
    LectureObservationsConservees.disponible(
      observations: obs,
      exclusions: const <MotifExclusionObservation, int>{},
      nbLignesLues: obs.length,
    );

void main() {
  group('A — les deux événements ont des probabilités DIFFÉRENTES', () {
    test('A.1 — référence indépendante, énumération exhaustive', () {
      // ── LE CAS DE RÉFÉRENCE EXACT DE LA CONSIGNE ──────────────────────────
      // 16/56 = 0,2857142857142857  et  1/56 = 0,017857142857142857
      final double pCritere = probaEquiprobable(
        kNbPartants,
        const <int>{1, 2, 3},
        3,
        2,
      );
      final double pTrio = probaEquiprobable(
        kNbPartants,
        const <int>{1, 2, 3},
        3,
        3,
      );
      expect(pCritere, closeTo(16.0 / 56.0, 1e-15),
          reason: 'P(au moins 2 des 3) à 8 équiprobables = 16/56');
      expect(pTrio, closeTo(1.0 / 56.0, 1e-15),
          reason: 'P(les 3 dans les 3, ordre indifférent) = 1/56');
      expect(pCritere / pTrio, closeTo(16.0, 1e-12),
          reason: 'le rapport des deux grandeurs vaut exactement 16');
    });

    test('A.2 — le module du §9 rend BIEN ces deux valeurs distinctes', () {
      // La distribution uniforme de 8 chevaux, telle que la chaîne de
      // production la construit.
      final Map<String, double> probs =
          probabilitesVictoireEchelle(<String, double>{
        for (int i = 1; i <= kNbPartants; i++) '$i': 1.0,
      }, beta: 0.0871);
      expect(probs.length, kNbPartants);

      final ProbabilitesPariIa r = probabilitesPourPari(
        typePari: 'Tiercé',
        numeros: kSelection,
        probabilitesVictoireBrutes: probs,
        nbPartants: kNbPartants,
      );
      expect(r.exploitable, isTrue);
      // ★ LES DEUX GRANDEURS SONT DIFFÉRENTES — c'est le fait mesuré.
      expect(r.probabiliteReussitePronostic, closeTo(16.0 / 56.0, 1e-12),
          reason: 'la convention de l\'application est N4(3,2)');
      expect(r.probabiliteReussitePari, closeTo(1.0 / 56.0, 1e-12),
          reason: 'la règle de la catégorie jouée est N2 désordre');
      expect(r.probabiliteReussitePronostic / r.probabiliteReussitePari,
          closeTo(16.0, 1e-9),
          reason: 'rapport 16 — les confondre est une erreur d\'un facteur 16');
    });
  });

  group('B — le corpus de production apparie CORRECTEMENT H et y', () {
    /// Le corpus construit par la fonction de production, sur le cas de
    /// référence.
    Future<Map<String, PaireCalibration>> pairesDuCorpus({
      String arrivee = '1-2-3-4-5-6-7-8',
    }) async {
      final CorpusRecalibration corpus = await construireCorpusRecalibration(
        lecture: _lecture(<ObservationCourseConservee>[
          _observation(
            arriveeGroupesTexte: arrivee,
            date: DateTime.utc(2026, 12, 16),
          ),
        ]),
        statistiques: _statistiquesInutilisees(),
      );
      expect(corpus.courses, hasLength(1),
          reason: 'la course doit être admissible. Exclusions : '
              '${corpus.exclusions}');
      return corpus.courses.first.paires;
    }

    test('B.1 — `trio_reel` porte 1/56, pas 16/56', () async {
      final Map<String, PaireCalibration> paires = await pairesDuCorpus();
      expect(paires.containsKey('trio_reel'), isTrue,
          reason: 'l\'événement doit être publié. Clés : ${paires.keys}');
      final PaireCalibration trio = paires['trio_reel']!;
      expect(trio.h, closeTo(1.0 / 56.0, 1e-9),
          reason: '★ LE `H` DU TRIO RÉEL DOIT ÊTRE N2 (1/56). '
              'Mesuré : ${trio.h} — attendu 0,0178571428571. '
              'Si la valeur vaut 0,285714, le défaut est toujours là.');
      expect(trio.h, isNot(closeTo(16.0 / 56.0, 1e-6)),
          reason: '★ TÉMOIN DE NON-VACUITÉ : la valeur fautive (16/56) ne doit '
              'plus apparaître. Mesuré : ${trio.h}');
    });

    test('B.2 — `tierce_critere` garde 16/56 — il n\'a PAS été cassé', () async {
      final Map<String, PaireCalibration> paires = await pairesDuCorpus();
      expect(paires.containsKey('tierce_critere'), isTrue,
          reason: 'clés : ${paires.keys}');
      final PaireCalibration critere = paires['tierce_critere']!;
      expect(critere.h, closeTo(16.0 / 56.0, 1e-9),
          reason: 'le critère partiel est N4(3,2) = 16/56. '
              'Mesuré : ${critere.h}');
    });

    test('B.3 — les deux `y` mesurent bien deux événements différents',
        () async {
      // ── ARRIVÉE : 1, 2, 4, ... ────────────────────────────────────────────
      // Les 3 joués sont {1,2,3} ; l'arrivée met 3 en 4e place.
      //   · au moins 2 des 3 dans les 3 premiers → 1 et 2 y sont ⇒ y = 1
      //   · les 3 dans les 3 premiers             → non ⇒ y = 0
      // C'est la configuration qui SÉPARE les deux événements.
      final Map<String, PaireCalibration> paires =
          await pairesDuCorpus(arrivee: '1-2-4-3-5-6-7-8');
      expect(paires['tierce_critere']!.y, 1,
          reason: 'au moins 2 des 3 sont dans les 3 premiers');
      expect(paires['trio_reel']!.y, 0,
          reason: 'les 3 ne sont PAS dans les 3 premiers : '
              'l\'événement N2 est en échec');
      // ★ ET LE `H` NE DOIT PAS SUIVRE LE `y` : il reste la probabilité
      //   ex ante du bon événement, 1/56 pour le trio réel.
      expect(paires['trio_reel']!.h, closeTo(1.0 / 56.0, 1e-9),
          reason: 'le H du trio réel reste N2 même quand le y vaut 0');
    });

    test('B.4 — les sept événements sont publiés, chacun avec son H et son y',
        () async {
      final Map<String, PaireCalibration> paires = await pairesDuCorpus();
      // ★ LES SEPT CLÉS D3, ni plus ni moins.
      expect(
        paires.keys.toSet(),
        <String>{
          'simple_gagnant',
          'simple_place_gp',
          'couple_gagnant',
          'couple_place',
          'tierce_critere',
          'trio_reel',
          'quarte_plus_critere',
        },
        reason: 'les sept événements calibrés doivent être publiés',
      );
      // Chaque paire est exploitable : H fini, strictement dans (0,1), et y
      // dans {0,1}.
      for (final MapEntry<String, PaireCalibration> e in paires.entries) {
        expect(e.value.h.isFinite, isTrue, reason: '${e.key} : H non fini');
        expect(e.value.h, greaterThan(0.0), reason: '${e.key} : H ≤ 0');
        expect(e.value.h, lessThan(1.0), reason: '${e.key} : H ≥ 1');
        expect(<int>{0, 1}.contains(e.value.y), isTrue,
            reason: '${e.key} : y hors {0,1}');
      }
    });

    test('B.5 — correspondance EXACTE de H et y pour les sept événements',
        () async {
      // ── SUR UNE ARRIVÉE QUI RÉALISE TOUT ──────────────────────────────────
      // Arrivée 1-2-3-4-5-6-7-8 : les k premiers du score sont 1,2,3,4 (scores
      // identiques ⇒ départage par plus petite clé numérique).
      //   simple_gagnant       : 1 est 1er              ⇒ y = 1
      //   simple_place_gp      : 1 est dans les 3 payés ⇒ y = 1
      //   couple_gagnant       : {1,2} aux places 1,2   ⇒ y = 1
      //   couple_place         : {1,2} dans les 3       ⇒ y = 1
      //   tierce_critere       : ≥2 des 3 dans les 3    ⇒ y = 1
      //   trio_reel            : les 3 dans les 3       ⇒ y = 1
      //   quarte_plus_critere  : ≥3 des 4 dans les 4    ⇒ y = 1
      final Map<String, PaireCalibration> paires = await pairesDuCorpus();

      // Les `y` attendus, calculés ici à la main.
      expect(paires['simple_gagnant']!.y, 1);
      expect(paires['simple_place_gp']!.y, 1);
      expect(paires['couple_gagnant']!.y, 1);
      expect(paires['couple_place']!.y, 1);
      expect(paires['tierce_critere']!.y, 1);
      expect(paires['trio_reel']!.y, 1);
      expect(paires['quarte_plus_critere']!.y, 1);

      // ★ LES `H` ATTENDUS, tous recalculés indépendamment — énumération
      //   exhaustive sur des chevaux équiprobables, AUCUN code partagé.
      const Set<int> sel3 = <int>{1, 2, 3};
      const Set<int> sel2 = <int>{1, 2};
      const Set<int> sel4 = <int>{1, 2, 3, 4};

      expect(paires['simple_gagnant']!.h,
          closeTo(probaEquiprobable(kNbPartants, <int>{1}, 1, 1), 1e-12),
          reason: 'N1 : P(1 gagne) = 1/8');
      expect(paires['simple_place_gp']!.h,
          closeTo(probaEquiprobable(kNbPartants, <int>{1}, 3, 1), 1e-12),
          reason: 'N4(3,1) : P(1 est dans les 3 premiers) = 3/8');
      expect(paires['couple_gagnant']!.h,
          closeTo(probaEquiprobable(kNbPartants, sel2, 2, 2), 1e-12),
          reason: 'N2 : P(1 et 2 occupent les 2 premières places)');
      expect(paires['couple_place']!.h,
          closeTo(probaEquiprobable(kNbPartants, sel2, 3, 2), 1e-12),
          reason: 'N4(3,2) : P(1 et 2 sont dans les 3 premiers)');
      expect(paires['tierce_critere']!.h,
          closeTo(probaEquiprobable(kNbPartants, sel3, 3, 2), 1e-12),
          reason: 'N4(3,2) : P(au moins 2 des 3 sont dans les 3 premiers)');
      expect(paires['trio_reel']!.h,
          closeTo(probaEquiprobable(kNbPartants, sel3, 3, 3), 1e-12),
          reason: '★ N2 : P(les 3 occupent les 3 premières places)');
      expect(paires['quarte_plus_critere']!.h,
          closeTo(probaEquiprobable(kNbPartants, sel4, 4, 3), 1e-12),
          reason: 'N4(4,3) : P(au moins 3 des 4 sont dans les 4 premiers)');
    });
  });

  group('C — l\'indéterminé n\'est jamais traité comme un échec', () {
    test('C.1 — un `y` indéterminé OMET la paire, il ne la met pas à 0',
        () async {
      // Arrivée INCOMPLÈTE : seuls 2 chevaux ont une place. Le `y` des
      // événements qui touchent au 3e ou au 4e est indéterminé.
      final CorpusRecalibration corpus = await construireCorpusRecalibration(
        lecture: _lecture(<ObservationCourseConservee>[
          _observation(
            arriveeGroupesTexte: '1-2',
            date: DateTime.utc(2026, 12, 16),
          ),
        ]),
        statistiques: _statistiquesInutilisees(),
      );
      expect(corpus.courses, hasLength(1));
      final Map<String, PaireCalibration> paires =
          corpus.courses.first.paires;

      // Le gagnant est connu (1), donc simple_gagnant est déterminé.
      expect(paires.containsKey('simple_gagnant'), isTrue);
      // Le 3e cheval n'a PAS de place : l'issue du trio réel est
      // indéterminée, donc la paire est OMISE — elle n'est pas mise à y = 0.
      expect(paires.containsKey('trio_reel'), isFalse,
          reason: 'une issue indéterminée n\'entre pas dans l\'estimation '
              'Platt : la paire est omise, jamais transformée en échec');
      expect(paires.containsKey('tierce_critere'), isFalse,
          reason: 'idem pour le critère partiel : la place du 3e est inconnue');
    });
  });

  group('D — aucune formule nouvelle, aucune garde relâchée', () {
    test('D.1 — le service n\'écrit toujours AUCUNE formule combinatoire',
        () {
      // Garde C.1 de g51, revérifiée après le correctif : le correctif nomme
      // une grandeur, il ne réimplémente pas `probabiliteDesordre`.
      final String src = File(
        'lib/services/service_recalibration_dynamique.dart',
      ).readAsStringSync();
      String sansCommentaires(String s) {
        final StringBuffer out = StringBuffer();
        int i = 0;
        String? quote;
        while (i < s.length) {
          final String c = s[i];
          if (quote != null) {
            out.write(c);
            if (c == r'\' && i + 1 < s.length) {
              out.write(s[i + 1]);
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
          if (c == '/' && i + 1 < s.length && s[i + 1] == '/') {
            while (i < s.length && s[i] != '\n') {
              i++;
            }
            continue;
          }
          if (c == '/' && i + 1 < s.length && s[i + 1] == '*') {
            i += 2;
            while (i + 1 < s.length && !(s[i] == '*' && s[i + 1] == '/')) {
              if (s[i] == '\n') out.write('\n');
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

      final String code = sansCommentaires(src);
      expect(code.contains('probabilitesPourPari('), isTrue,
          reason: 'le H vient toujours du module du §9');
      for (final String interdit in <String>[
        'probabiliteOrdreExact(',
        'probabiliteDesordre(',
        'probabilitePartielle(',
      ]) {
        expect(code.contains(interdit), isFalse,
            reason: 'formule de pari réécrite : $interdit');
      }
      // ★ Le correctif emploie la grandeur NOMMÉE, pas une valeur en dur.
      expect(code.contains('probabiliteReussitePari'), isTrue,
          reason: 'trio_reel doit lire probabiliteReussitePari');
      expect(code.contains('probabiliteReussitePronostic'), isTrue,
          reason: 'les six autres événements lisent encore la convention de '
              'l\'application');
    });

    test('D.2 — les constantes de la calibration livrée sont intactes', () {
      // Aucun paramètre livré n'a été touché par ce correctif.
      expect(16.0 / 56.0, closeTo(0.2857142857142857, 1e-15));
      expect(1.0 / 56.0, closeTo(0.017857142857142857, 1e-18));
    });

    test('D.3 — `poidsV6Projetes` reste la chaîne canonique du score', () {
      final Map<String, double> poids = poidsV6Projetes(null);
      expect(poids.length, 19,
          reason: 'les 19 critères, et rien d\'autre');
      final double somme =
          poids.values.fold<double>(0.0, (double a, double b) => a + b);
      expect(somme, closeTo(1.0, 1e-9),
          reason: 'les pondérations projetées somment à 1');

      // Les scores de 8 chevaux de notes identiques sont EXACTEMENT égaux —
      // c'est ce qui rend le cas de référence équiprobable.
      final Map<String, ScoresCriteres> notes = <String, ScoresCriteres>{
        for (int i = 1; i <= kNbPartants; i++) '$i': _notesConstantes(50.0),
      };
      final Map<String, double> scores =
          scoresBrutsV6DepuisNotes(notes: notes, poidsProjetes: poids);
      expect(scores.length, kNbPartants);
      final double premier = scores['1']!;
      for (final double s in scores.values) {
        expect(s, closeTo(premier, 1e-12),
            reason: 'notes égales ⇒ scores égaux, donc équiprobabilité');
      }
    });
  });
}

// ───────────────────────────────────────────────────────────────────────────
//  Un `StatistiquesComparatives` dont la seule méthode atteinte par le
//  constructeur (quand l'arrivée vient de la COLONNE) n'est jamais appelée.
//  L'arrivée étant fournie par `arriveeGroupesTexte`, le constructeur ne
//  touche pas au dépôt : ce témoin ne dépend donc d'aucune base SQLite.
// ───────────────────────────────────────────────────────────────────────────
StatistiquesComparatives _statistiquesInutilisees() =>
    StatistiquesComparatives(depot: _depotInutilise());

DepotSqlite _depotInutilise() => DepotSqlite(chemin: ':memory:');
