// ═══════════════════════════════════════════════════════════════════════════
//  CHANTIER 56 / LOT 3 / É9 — BRIQUE 4
//  SIMULATION COMPARATIVE ET ROI, SUR RAPPORTS OFFICIELS RÉELLEMENT PUBLIÉS
// ═══════════════════════════════════════════════════════════════════════════
///
///  CE QUI EST ÉPROUVÉ ICI
///  ──────────────────────
///    R1   une simulation n'est POSSIBLE que si un résultat officiel
///         exploitable est conservé ; sinon elle est déclarée INDISPONIBLE
///         avec son motif, jamais rendue à 0 ;
///    R2   le montant reversé vient du MOTEUR UNIQUE, pas d'une
///         multiplication mise × dividende recalculée ici. Vérifié en
///         comparant au `VerdictGain` obtenu par appel direct du moteur ;
///    R3   une mise non fournie rend la simulation indisponible : aucun
///         montant n'est inventé ;
///    R4   l'agrégation distingue GAGNANTE, PERDANTE, REMBOURSÉE, et
///         conserve les exclusions avec leur motif ;
///    R5   ⛔ LE POINT LE PLUS IMPORTANT : les taux portent sur les courses
///         SIMULABLES, jamais sur les courses EXAMINÉES. Une exclusion n'est
///         ni un échec ni une réussite ;
///    R5bis deux bilans dont les effectifs simulables diffèrent ne sont PAS
///         comparables directement — la comparaison doit être signalée ;
///    R6   un libellé de pari non répertorié fait REFUSER le moteur, et la
///         simulation le remonte sans substituer de type par défaut ;
///    R7   aucun type de pari historique, aucune mise réelle, aucun rapport
///         PMU n'est inventé : les rapports utilisés sont ceux fournis.
///
///  ⚠️ Ce test ne simule AUCUN gain réellement encaissé. Il vérifie un calcul
///     de SIMULATION sous règles explicites et mises identiques.
// ═══════════════════════════════════════════════════════════════════════════
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart' show inMemoryDatabasePath;

import 'package:pronostic_hippique/data/connaissances/_adapters/depot_sqlite.dart';
import 'package:pronostic_hippique/models/zt_models.dart';
import 'package:pronostic_hippique/services/gain_calculator.dart' show RapportPmu;
//   ★ L'ORACLE. Ce fichier de TEST importe le socle délibérément : la garde
//     architecturale B0/1 ne scrute que `lib/`, et c'est PRÉCISÉMENT parce que
//     la production ne peut pas l'importer que la projection locale de
//     `statistiques_comparatives.dart` doit être confrontée au socle réel.
import 'package:pronostic_hippique/services/gain_pmu_types.dart' show EtatGain;
import 'package:pronostic_hippique/services/moteur_gain_pmu.dart'
    show VerdictGain;
import 'package:pronostic_hippique/services/resolution_gain_ticket_pmu.dart'
    show
        ResultatOfficielCourse,
        TicketAGainResoudre,
        resoudreGainTicketDepuisDonnees;
import 'package:pronostic_hippique/services/resultat_officiel_repository.dart'
    show EntreeResultatOfficiel, IdentiteCoursePmu;
import 'package:pronostic_hippique/services/statistiques_comparatives.dart';

ZtPartant _p(String n) => ZtPartant(
      numero: n,
      nom: 'C$n',
      driver: '',
      entraineur: '',
      proprietaire: '',
      gains: '',
      record: '',
      musique: '',
      cote: '',
      ageSexe: '',
    );

List<ZtPartant> _sel(List<String> numeros) =>
    <ZtPartant>[for (final String n in numeros) _p(n)];

/// Un rapport PMU réel dans sa FORME, avec des valeurs explicitement fournies
/// par le test — aucune n'est présentée comme un rapport historique réel.
RapportPmu _rapport({
  required String code,
  required String libelle,
  required String combinaison,
  required double dividende,
  int rang = 1,
  bool rembourse = false,
}) =>
    RapportPmu(
      typePari: code,
      combinaison: combinaison,
      dividende: dividende,
      estOrdre: false,
      libelleOfficiel: libelle,
      codePariOfficiel: code,
      rangCombinaisonPayable: rang,
      rembourse: rembourse,
      miseBaseCentimes: 100,
      dividendeUnite: 'PourUnEuro',
    );

EntreeResultatOfficiel _entree({
  required String courseKey,
  required List<List<int>>? arrivee,
  required List<RapportPmu> rapports,
}) {
  final IdentiteCoursePmu id = IdentiteCoursePmu.depuisCourseKey(courseKey)!;
  return EntreeResultatOfficiel(
    identite: id,
    arriveeGroupes: arrivee,
    arriveeDefinitive: true,
    rapports: rapports,
    statutsPartants: null,
    dateRecuperation: null,
  );
}

void main() {
  late StatistiquesComparatives st;

  setUpAll(() {
    st = StatistiquesComparatives(
      depot: DepotSqlite(chemin: inMemoryDatabasePath),
    );
  });

  group('R1 — indisponibilité avant toute valeur', () {
    test('R1 sans résultat officiel conservé, la simulation est INDISPONIBLE',
        () {
      final ResultatSimule<ResultatSimulationPari> r = st.simulerPari(
        courseKey: 'R1C1_01012026',
        libelleTypePari: 'Simple Gagnant',
        selection: _sel(<String>['1']),
        miseParCourse: 1.0,
        entreeOfficielle: null,
      );

      //   `entreeOfficielle: null` déclenche une lecture du dépôt réel, qui
      //   ne contient rien dans ce test → indisponible.
      expect(r.estDisponible, isFalse,
          reason: '★ aucune valeur n\'est publiée sans résultat officiel');
      expect(r.valeur, isNull);
      expect(r.motifIndisponibilite, isNotNull);
    });

    test('R1bis une entrée sans rapports est inexploitable', () {
      final ResultatSimule<ResultatSimulationPari> r = st.simulerPari(
        courseKey: 'R1C1_01012026',
        libelleTypePari: 'Simple Gagnant',
        selection: _sel(<String>['1']),
        miseParCourse: 1.0,
        entreeOfficielle: _entree(
          courseKey: 'R1C1_01012026',
          arrivee: <List<int>>[
            <int>[1],
          ],
          rapports: const <RapportPmu>[],
        ),
      );

      expect(r.estDisponible, isFalse);
      expect(r.motifIndisponibilite, contains('incomplet'));
    });
  });

  group('R2 — le montant vient du MOTEUR UNIQUE', () {
    test('R2 le montant reversé est identique à celui du moteur appelé à nu',
        () {
      const String cle = 'R1C1_01012026';
      final List<RapportPmu> rapports = <RapportPmu>[
        _rapport(
          code: 'E_SIMPLE_GAGNANT',
          libelle: 'e-Simple Gagnant',
          combinaison: '1',
          dividende: 5.0,
        ),
      ];
      final List<List<int>> arrivee = <List<int>>[
        <int>[1],
        <int>[2],
        <int>[3],
      ];

      //   ── Chemin A : par le service de statistiques.
      final ResultatSimule<ResultatSimulationPari> sim = st.simulerPari(
        courseKey: cle,
        libelleTypePari: 'Simple Gagnant',
        selection: _sel(<String>['1']),
        miseParCourse: 2.0,
        entreeOfficielle: _entree(
          courseKey: cle,
          arrivee: arrivee,
          rapports: rapports,
        ),
      );

      //   ── Chemin B : appel direct du moteur, sans passer par le service.
      final VerdictGain direct = resoudreGainTicketDepuisDonnees(
        ticket: TicketAGainResoudre.ticketSimple(
          libelleTypePari: 'Simple Gagnant',
          numerosJoues: <int>[1],
          mise: 2.0,
        ),
        resultat: ResultatOfficielCourse(
          arriveeGroupes: arrivee,
          arriveeDefinitive: true,
          rapports: rapports,
        ),
      );

      expect(sim.estDisponible, isTrue);
      expect(sim.valeur!.etat, IssueSimulation.attribue);
      expect(sim.valeur!.montantReverse, direct.montantReverse,
          reason: '★ identité stricte : le service ne recalcule AUCUN montant');
      expect(sim.valeur!.montantGagne, direct.total);
      expect(sim.valeur!.montantRembourse, direct.remboursement);
    });

    test('R2bis un ticket perdant est un fait établi, pas une indisponibilité',
        () {
      const String cle = 'R1C1_01012026';
      final ResultatSimule<ResultatSimulationPari> sim = st.simulerPari(
        courseKey: cle,
        libelleTypePari: 'Simple Gagnant',
        selection: _sel(<String>['9']),
        miseParCourse: 1.0,
        entreeOfficielle: _entree(
          courseKey: cle,
          arrivee: <List<int>>[
            <int>[1],
            <int>[2],
            <int>[3],
          ],
          rapports: <RapportPmu>[
            _rapport(
              code: 'E_SIMPLE_GAGNANT',
              libelle: 'e-Simple Gagnant',
              combinaison: '1',
              dividende: 5.0,
            ),
          ],
        ),
      );

      expect(sim.estDisponible, isTrue,
          reason: '★ perdre est une CONCLUSION, pas une absence de donnée');
      expect(sim.valeur!.etat, IssueSimulation.perdu);
      expect(sim.valeur!.montantReverse, 0.0);
      expect(sim.valeur!.beneficeNet, -1.0,
          reason: '★ un bénéfice net négatif est la traduction honnête d\'une '
              'perte, jamais une valeur absolue');
    });
  });

  group('R3 — aucune mise inventée', () {
    test('R3 une mise nulle ou absente rend la simulation indisponible', () {
      final ResultatSimule<ResultatSimulationPari> r = st.simulerPari(
        courseKey: 'R1C1_01012026',
        libelleTypePari: 'Simple Gagnant',
        selection: _sel(<String>['1']),
        miseParCourse: 0.0,
      );

      expect(r.estDisponible, isFalse);
      expect(r.motifIndisponibilite, contains('mise'));
    });

    test('R3bis une sélection vide rend la simulation indisponible', () {
      final ResultatSimule<ResultatSimulationPari> r = st.simulerPari(
        courseKey: 'R1C1_01012026',
        libelleTypePari: 'Simple Gagnant',
        selection: const <ZtPartant>[],
        miseParCourse: 1.0,
      );

      expect(r.estDisponible, isFalse);
    });
  });

  group('R4 — l\'agrégation distingue les issues', () {
    test('R4 gagnantes, perdantes et indisponibles sont comptées séparément',
        () {
      Map<String, ResultatSimule<ResultatSimulationPari>> cas() =>
          <String, ResultatSimule<ResultatSimulationPari>>{
            'A': const ResultatSimule<ResultatSimulationPari>.disponible(
              ResultatSimulationPari(
                libelleTypePari: 'Simple Gagnant',
                numerosJoues: <int>[1],
                miseParCourse: 1.0,
                montantReverse: 5.0,
                montantGagne: 5.0,
                montantRembourse: 0.0,
                etat: IssueSimulation.attribue,
              ),
            ),
            'B': const ResultatSimule<ResultatSimulationPari>.disponible(
              ResultatSimulationPari(
                libelleTypePari: 'Simple Gagnant',
                numerosJoues: <int>[2],
                miseParCourse: 1.0,
                montantReverse: 0.0,
                montantGagne: 0.0,
                montantRembourse: 0.0,
                etat: IssueSimulation.perdu,
              ),
            ),
            'C': const ResultatSimule<ResultatSimulationPari>.indisponible(
              'aucun résultat officiel conservé pour cette course',
            ),
          };

      final BilanSimulation b = StatistiquesComparatives.agreger(
        libelleTypePari: 'Simple Gagnant',
        miseParCourse: 1.0,
        resultats: cas(),
      );

      expect(b.nbCoursesExaminees, 3);
      expect(b.nbCoursesSimulables, 2);
      expect(b.nbCoursesExclues, 1);
      expect(b.nbGagnantes, 1);
      expect(b.nbPerdantes, 1);
      expect(b.motifsExclusion, hasLength(1),
          reason: '★ l\'exclusion est MOTIVÉE, pas silencieuse');
      expect(b.misesEngagees, closeTo(2.0, 1e-12),
          reason: '★ seules les courses simulables engagent une mise');
      expect(b.montantReverse, closeTo(5.0, 1e-12));
      expect(b.beneficeNet, closeTo(3.0, 1e-12));
      expect(b.roi, closeTo(1.5, 1e-12));
    });
  });

  group('R5 — le dénominateur des taux', () {
    test('R5 le taux de réussite porte sur les courses SIMULABLES', () {
      final Map<String, ResultatSimule<ResultatSimulationPari>> resultats =
          <String, ResultatSimule<ResultatSimulationPari>>{
        'A': const ResultatSimule<ResultatSimulationPari>.disponible(
          ResultatSimulationPari(
            libelleTypePari: 'Tiercé',
            numerosJoues: <int>[1, 2, 3],
            miseParCourse: 1.0,
            montantReverse: 10.0,
            montantGagne: 10.0,
            montantRembourse: 0.0,
            etat: IssueSimulation.attribue,
          ),
        ),
        //   Quatre courses EXCLUES : elles ne doivent NI améliorer NI dégrader
        //   le taux.
        for (int i = 0; i < 4; i++)
          'X$i': const ResultatSimule<ResultatSimulationPari>.indisponible(
            'aucun résultat officiel conservé pour cette course',
          ),
      };

      final BilanSimulation b = StatistiquesComparatives.agreger(
        libelleTypePari: 'Tiercé',
        miseParCourse: 1.0,
        resultats: resultats,
      );

      expect(b.nbCoursesExaminees, 5);
      expect(b.nbCoursesSimulables, 1);
      expect(b.tauxReussite, closeTo(1.0, 1e-12),
          reason: '★ 1 gagnante sur 1 SIMULABLE = 100 %, et non 1 sur 5 = 20 %. '
              'Une exclusion n\'est ni un échec ni une réussite');
    });

    test('R5bis deux effectifs simulables différents ne sont pas comparables',
        () {
      BilanSimulation bilanDe(int simulables, int gagnantes) {
        return StatistiquesComparatives.agreger(
          libelleTypePari: 'Tiercé',
          miseParCourse: 1.0,
          resultats: <String, ResultatSimule<ResultatSimulationPari>>{
            for (int i = 0; i < simulables; i++)
              'S$i': ResultatSimule<ResultatSimulationPari>.disponible(
                ResultatSimulationPari(
                  libelleTypePari: 'Tiercé',
                  numerosJoues: const <int>[1, 2, 3],
                  miseParCourse: 1.0,
                  montantReverse: i < gagnantes ? 10.0 : 0.0,
                  montantGagne: i < gagnantes ? 10.0 : 0.0,
                  montantRembourse: 0.0,
                  etat: i < gagnantes ? IssueSimulation.attribue : IssueSimulation.perdu,
                ),
              ),
          },
        );
      }

      final BilanSimulation petit = bilanDe(2, 1); // 50 % sur 2
      final BilanSimulation grand = bilanDe(200, 100); // 50 % sur 200

      //   Les deux valent 50 %, mais l'un repose sur 2 courses et l'autre sur
      //   200. Les effectifs sont PUBLIÉS pour que ce fait soit visible.
      expect(petit.tauxReussite, closeTo(0.5, 1e-12));
      expect(grand.tauxReussite, closeTo(0.5, 1e-12));
      expect(petit.nbCoursesSimulables, isNot(grand.nbCoursesSimulables),
          reason: '★ même taux, effectifs incomparables : le lecteur doit voir '
              'les effectifs, et le service les publie');
    });
  });

  group('R6 — aucun type de pari substitué', () {
    test('R6 un libellé non répertorié est REFUSÉ, jamais remplacé', () {
      const String cle = 'R1C1_01012026';
      final ResultatSimule<ResultatSimulationPari> r = st.simulerPari(
        courseKey: cle,
        libelleTypePari: 'Pari Maison Inventé',
        selection: _sel(<String>['1']),
        miseParCourse: 1.0,
        entreeOfficielle: _entree(
          courseKey: cle,
          arrivee: <List<int>>[
            <int>[1],
          ],
          rapports: <RapportPmu>[
            _rapport(
              code: 'E_SIMPLE_GAGNANT',
              libelle: 'e-Simple Gagnant',
              combinaison: '1',
              dividende: 5.0,
            ),
          ],
        ),
      );

      expect(r.estDisponible, isFalse,
          reason: '★ le moteur refuse un type non répertorié ; le service '
              'remonte ce refus au lieu de substituer un type plausible');
      expect(r.motifIndisponibilite, isNotNull);
    });
  });

  group('R7 — aucun rapport inventé', () {
    test('R7 les rapports utilisés sont ceux fournis, sans complément', () {
      const String cle = 'R1C1_01012026';
      //   Un SEUL rapport, pour un Quinté+ : le moteur ne peut pas payer un
      //   Quinté+ sans le rapport Quinté+. Il doit refuser, non improviser.
      final ResultatSimule<ResultatSimulationPari> r = st.simulerPari(
        courseKey: cle,
        libelleTypePari: 'Quinté+',
        selection: _sel(<String>['1', '2', '3', '4', '5']),
        miseParCourse: 2.0,
        entreeOfficielle: _entree(
          courseKey: cle,
          arrivee: <List<int>>[
            <int>[1],
            <int>[2],
            <int>[3],
            <int>[4],
            <int>[5],
          ],
          rapports: <RapportPmu>[
            _rapport(
              code: 'E_SIMPLE_GAGNANT',
              libelle: 'e-Simple Gagnant',
              combinaison: '1',
              dividende: 5.0,
            ),
          ],
        ),
      );

      //   Le moteur ne peut pas établir un gain de Quinté+ : l'issue est
      //   `nonDetermine`, convertie en indisponibilité par le service.
      expect(r.estDisponible, isFalse,
          reason: '★ aucun rapport Quinté+ n\'existe : le service ne fabrique '
              'ni dividende ni conclusion');
    });
  });

  // ═══════════════════════════════════════════════════════════════════════════
  //  GROUPE R8 — LA PROJECTION LOCALE EST EXACTEMENT CELLE DU SOCLE
  //
  //  `statistiques_comparatives.dart` ne peut pas importer `gain_pmu_types.dart`
  //  (garde architecturale B0/1 : liste FERMÉE de neuf importateurs). L'issue
  //  y est donc projetée dans une énumération LOCALE, `IssueSimulation`,
  //  construite à partir des seuls getters publics de `VerdictGain`.
  //
  //  Ce groupe est la CONTRE-ÉPREUVE de cette projection. Il prend le socle
  //  RÉEL, `EtatGain`, comme oracle indépendant — un test peut l'importer, la
  //  garde ne scrutant que `lib/`. Pour chaque issue produite par le moteur, il
  //  vérifie que la projection locale porte EXACTEMENT le même état.
  //
  //  Sans ce groupe, une erreur d'aiguillage (par exemple tester le
  //  remboursement avant le gain) resterait verte : les montants seraient
  //  justes, seul l'état affiché serait faux.
  // ═══════════════════════════════════════════════════════════════════════════
  group('R8 — la projection locale est identique au socle', () {
    /// Oracle : traduit l'état RÉEL du moteur vers le vocabulaire local.
    /// Écrit ici, dans le test, en regardant le socle — pas dans `lib/`.
    IssueSimulation attenduDepuisSocle(EtatGain e) {
      switch (e) {
        case EtatGain.attribue:
          return IssueSimulation.attribue;
        case EtatGain.perdu:
          return IssueSimulation.perdu;
        case EtatGain.rembourse:
          return IssueSimulation.rembourse;
        case EtatGain.nonDetermine:
          return IssueSimulation.nonDetermine;
      }
    }

    /// Fait passer un jeu de rapports par les DEUX chemins et compare.
    void verifierIdentite({
      required String libellePari,
      required List<int> joues,
      required List<List<int>> arrivee,
      required List<RapportPmu> rapports,
      required EtatGain etatAttendu,
    }) {
      const String cle = 'R1C1_01012026';

      final ResultatSimule<ResultatSimulationPari> sim = st.simulerPari(
        courseKey: cle,
        libelleTypePari: libellePari,
        selection: <ZtPartant>[
          for (final int n in joues) _p('$n'),
        ],
        miseParCourse: 1.0,
        entreeOfficielle: _entree(
          courseKey: cle,
          arrivee: arrivee,
          rapports: rapports,
        ),
      );

      //   Chemin B — le moteur à nu, seul juge de l'état.
      final VerdictGain direct = resoudreGainTicketDepuisDonnees(
        ticket: TicketAGainResoudre.ticketSimple(
          libelleTypePari: libellePari,
          numerosJoues: joues,
          mise: 1.0,
        ),
        resultat: ResultatOfficielCourse(
          arriveeGroupes: arrivee,
          arriveeDefinitive: true,
          rapports: rapports,
        ),
      );

      //   Le moteur doit bien produire l'état que ce cas prétend éprouver —
      //   sinon le test ne mesurerait pas ce qu'il annonce.
      expect(direct.etat, etatAttendu,
          reason: '★ le cas de test doit réellement produire '
              '${etatAttendu.name} — sinon la contre-épreuve est vide');

      final IssueSimulation attendu = attenduDepuisSocle(direct.etat);

      if (direct.etat == EtatGain.nonDetermine) {
        //   Le service convertit la non-détermination en INDISPONIBILITÉ :
        //   c'est le contrat de `simulerPari`, pas une perte d'information.
        expect(sim.estDisponible, isFalse,
            reason: '★ nonDetermine ⇒ indisponibilité, jamais un zéro');
        expect(sim.motifIndisponibilite, direct.explication,
            reason: '★ la raison remontée est celle du MOTEUR, non reformulée');
        return;
      }

      expect(sim.estDisponible, isTrue);
      final ResultatSimulationPari v = sim.valeur!;

      expect(v.etat, attendu,
          reason: '★ la projection locale doit porter EXACTEMENT l\'état du '
              'socle (${direct.etat.name}), et non un état voisin');
      expect(v.montantReverse, direct.montantReverse);
      expect(v.montantGagne, direct.total);
      expect(v.montantRembourse, direct.remboursement);

      //   ★ L'INVARIANT MÉTIER : un remboursement n'est ni un gain ni une
      //     perte. Il est vérifié sur la projection, pas seulement au moteur.
      if (direct.etat == EtatGain.rembourse) {
        expect(v.etat, isNot(IssueSimulation.attribue),
            reason: '★ une mise rendue n\'est PAS un gain');
        expect(v.etat, isNot(IssueSimulation.perdu),
            reason: '★ une mise rendue n\'est PAS une perte');
        expect(v.montantGagne, 0.0,
            reason: '★ le gain d\'un remboursement reste nul');
        expect(v.beneficeNet, 0.0,
            reason: '★ mise rendue sur mise engagée ⇒ bénéfice net nul');
      }
      if (direct.etat == EtatGain.perdu) {
        expect(v.montantRembourse, 0.0,
            reason: '★ une perte ne restitue aucune mise');
        expect(v.beneficeNet, -1.0);
      }
    }

    test('R8a état `attribue` — projection identique', () {
      verifierIdentite(
        libellePari: 'Simple Gagnant',
        joues: <int>[1],
        arrivee: <List<int>>[
          <int>[1],
          <int>[2],
          <int>[3],
        ],
        rapports: <RapportPmu>[
          _rapport(
            code: 'E_SIMPLE_GAGNANT',
            libelle: 'e-Simple Gagnant',
            combinaison: '1',
            dividende: 5.0,
          ),
        ],
        etatAttendu: EtatGain.attribue,
      );
    });

    test('R8b état `perdu` — projection identique', () {
      verifierIdentite(
        libellePari: 'Simple Gagnant',
        joues: <int>[9],
        arrivee: <List<int>>[
          <int>[1],
          <int>[2],
          <int>[3],
        ],
        rapports: <RapportPmu>[
          _rapport(
            code: 'E_SIMPLE_GAGNANT',
            libelle: 'e-Simple Gagnant',
            combinaison: '1',
            dividende: 5.0,
          ),
        ],
        etatAttendu: EtatGain.perdu,
      );
    });

    test('R8c état `rembourse` — projection identique, ni gain ni perte', () {
      //   ★ MESURÉ avant d'écrire ce cas, puisqu'un cas mal formé rendrait la
      //     contre-épreuve VIDE (elle passerait en comparant deux
      //     `nonDetermine`). Deux pièges effectivement rencontrés :
      //       • une arrivée de 2 rangs rend le Tiercé NON CONCLUANT — le
      //         moteur refuse, à raison, une comparaison partielle ;
      //       • une arrivée groupée `[9,4,15]` déclare un EX Æ QUO au rang 1,
      //         et l'ordre relatif n'existe alors pas.
      //     Il faut donc un groupe PAR CHEVAL, sur au moins trois rangs.
      verifierIdentite(
        libellePari: 'Tiercé',
        joues: <int>[9, 4, 15],
        arrivee: <List<int>>[
          <int>[9],
          <int>[4],
          <int>[15],
          <int>[1],
          <int>[2],
          <int>[3],
        ],
        rapports: <RapportPmu>[
          _rapport(
            code: 'E_TIERCE',
            libelle: 'e-Tiercé Ordre',
            combinaison: '9-4-15',
            dividende: 477.40,
            rembourse: true,
          ),
        ],
        etatAttendu: EtatGain.rembourse,
      );
    });

    test('R8d état `nonDetermine` — projection identique, remontée du motif',
        () {
      //   Aucun rapport Quinté+ n'est publié : le moteur ne peut rien établir.
      verifierIdentite(
        libellePari: 'Quinté+',
        joues: <int>[1, 2, 3, 4, 5],
        arrivee: <List<int>>[
          <int>[1],
          <int>[2],
          <int>[3],
          <int>[4],
          <int>[5],
        ],
        rapports: <RapportPmu>[
          _rapport(
            code: 'E_SIMPLE_GAGNANT',
            libelle: 'e-Simple Gagnant',
            combinaison: '1',
            dividende: 5.0,
          ),
        ],
        etatAttendu: EtatGain.nonDetermine,
      );
    });
  });
}
