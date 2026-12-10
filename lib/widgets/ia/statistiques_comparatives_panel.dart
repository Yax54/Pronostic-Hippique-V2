// ═══════════════════════════════════════════════════════════════════════════
//  CHANTIER 56 / LOT 3 / É9 — BRIQUE 4
//  PANNEAU DES STATISTIQUES COMPARATIVES — PREMIER CONSOMMATEUR APPLICATIF
// ═══════════════════════════════════════════════════════════════════════════
///
///  RÔLE
///  ────
///  Rend RÉELLEMENT ACCESSIBLES à l'utilisateur les indicateurs comparatifs
///  produits par `StatistiquesComparatives`. Avant ce fichier, le service
///  existait, était testé, et n'avait AUCUN consommateur : ses statistiques
///  n'étaient consultables nulle part.
///
///  ── CE QUE CE PANNEAU N'EST PAS ───────────────────────────────────────────
///
///   • Il ne REMPLACE aucune statistique historique. Il s'ajoute sous la
///     section « Vos paris suivis » de l'onglet Statistiques, qui garde ses
///     propres calculs (`IaStats`, `IaMemoryService`) strictement intacts.
///   • Il ne touche PAS à l'apprentissage : il n'importe pas
///     `ia_memory_service.dart` en écriture, n'appelle aucun `enregistrer*`,
///     et ne modifie ni poids ni seuil ni calibration.
///   • Il n'écrit RIEN en base : lecture seule, comme le service qu'il pilote.
///   • Il ne relance PAS le moteur IA : aucun recalcul rétroactif.
///
///  ── LA DISTINCTION QUI GOUVERNE TOUT L'AFFICHAGE ─────────────────────────
///
///   · Une MESURE porte sur des états réellement conservés ;
///   · une SIMULATION porte sur des règles de pari et une mise identique,
///     appliquées à des rapports officiels RÉELLEMENT publiés ;
///   · un GAIN RÉELLEMENT ENCAISSÉ n'est pas calculé ici du tout.
///
///   Un libellé ambigu ferait passer une simulation pour un gain. Chaque
///   bloc porte donc son mot : « simulé ».
// ═══════════════════════════════════════════════════════════════════════════
library;

import 'package:flutter/material.dart';

import '../../data/connaissances/_adapters/depot_sqlite.dart';
import '../../data/connaissances/_adapters/pont_elo.dart';
import '../../services/conservation_comparative_t0.dart'
    show
        ConservationComparativeT0,
        ConservationCourse,
        SituationComparaison,
        VerdictVerrouillage;
import '../../services/mesure_m1_m2_m3.dart' show MesuresM1M2M3;
import '../../services/statistiques_comparatives.dart';

/// Une course retenue pour l'analyse comparative.
class _CourseCandidate {
  _CourseCandidate({
    required this.cleIdentite,
    required this.cleCourse,
  });

  final String cleIdentite;
  final String cleCourse;
}

/// Le résultat complet d'une analyse de cohorte, prêt à l'affichage.
class _AnalyseCohorte {
  _AnalyseCohorte({
    required this.nbCoursesConservees,
    required this.nbCoursesAvecEtatComplet,
    required this.nbCoursesAvecResultatOfficiel,
    required this.exclusions,
    required this.situations,
    required this.profondeurs,
    required this.bilanSimpleGagnant,
    required this.bilanQuinte,
    required this.nbPronosticsIdentiques,
    required this.nbPronosticsChampIdentiqueOrdreDifferent,
    required this.amplitudeMoyenne,
    required this.amplitudeMaximale,
    required this.nbAmplitudesMesurables,
    required this.nbChevauxDeplaces,
    required this.nbEntrees,
    required this.nbSorties,
    required this.rangMoyenB,
    required this.rangMoyenS,
    required this.nbRangMoyenMesurable,
    required this.mesuresM1M2M3,
    required this.referencePMU,

    required this.nbRefPmuT0,
    required this.nbRefPmuT10,
  });

  final int nbCoursesConservees;
  final int nbCoursesAvecEtatComplet;
  final int nbCoursesAvecResultatOfficiel;

  /// Motif d'exclusion → nombre de courses. Jamais un total muet.
  final Map<String, int> exclusions;

  /// Situation contractuelle → nombre de courses.
  /// Situation → nombre de courses. Clé = LIBELLÉ, pas valeur d'énumération.
  final Map<String, int> situations;

  final Map<int, int> profondeurs;
  final BilanSimulation? bilanSimpleGagnant;
  final BilanSimulation? bilanQuinte;

  final int nbPronosticsIdentiques;
  final int nbPronosticsChampIdentiqueOrdreDifferent;

  final double? amplitudeMoyenne;
  final int? amplitudeMaximale;
  final int nbAmplitudesMesurables;

  /// Nombre total de chevaux dont le rang a changé, toutes courses confondues.
  final int nbChevauxDeplaces;

  final int nbEntrees;
  final int nbSorties;

  final double? rangMoyenB;
  final double? rangMoyenS;
  final int nbRangMoyenMesurable;

  final int mesuresM1M2M3;
  final Map<ReferenceTemporelle, int> referencePMU;

  final int nbRefPmuT0;
  final int nbRefPmuT10;
}

class StatistiquesComparativesPanel extends StatefulWidget {
  const StatistiquesComparativesPanel({super.key});

  @override
  State<StatistiquesComparativesPanel> createState() =>
      _StatistiquesComparativesPanelState();
}

class _StatistiquesComparativesPanelState
    extends State<StatistiquesComparativesPanel> {
  static const Color _card = Color(0xFF111F30);
  static const Color _gold = Color(0xFFFFD700);

  bool _chargement = true;
  String? _erreur;
  _AnalyseCohorte? _analyse;

  /// Mise de simulation UNIQUE, appliquée à toutes les courses.
  ///
  /// ⚠️ C'est une mise de SIMULATION, explicitement affichée comme telle. Elle
  ///    n'est présentée nulle part comme une mise réellement engagée.
  static const double kMiseSimulation = 1.0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _charger());
  }

  DepotSqlite? get _depot => PontElo.instance.depotPourSauvegarde;

  Future<void> _charger() async {
    final DepotSqlite? depot = _depot;
    if (depot == null) {
      if (!mounted) return;
      setState(() {
        _chargement = false;
        _erreur = 'Base de connaissances non ouverte sur cet appareil.';
      });
      return;
    }

    try {
      final StatistiquesComparatives st =
          StatistiquesComparatives(depot: depot);
      final ConservationComparativeT0 conservation =
          ConservationComparativeT0(depot: depot);

      // ── 1. Inventaire des courses conservées ──────────────────────────────
      final List<Map<String, Object?>> lignes =
          await depot.requeteBruteParametree(
        'SELECT p.cle_identite, p.cle_course '
        'FROM c56_pronostic_initial p '
        'WHERE p.cle_identite IS NOT NULL AND p.cle_identite <> \'\' '
        'ORDER BY p.instant_t0 DESC',
        const <Object?>[],
      );

      final List<_CourseCandidate> courses = <_CourseCandidate>[
        for (final Map<String, Object?> l in lignes)
          if (l['cle_identite'] is String &&
              (l['cle_identite'] as String).isNotEmpty &&
              l['cle_course'] is String &&
              (l['cle_course'] as String).isNotEmpty)
            _CourseCandidate(
              cleIdentite: l['cle_identite'] as String,
              cleCourse: l['cle_course'] as String,
            ),
      ];

      // ── 2. Parcours de la cohorte ────────────────────────────────────────
      final Map<String, int> exclusions = <String, int>{};

      /// Situations exprimées en LIBELLÉS, pas en valeurs d'énumération.
      ///
      /// ⚠️ Pourquoi : les neuf situations contractuelles ne se répartissent
      ///    PAS toutes sur `SituationComparaison` (qui en porte six). Trois
      ///    d'entre elles vivent ailleurs dans le modèle conservé :
      ///    « Clôture retardée » et « Clôture manquée » dans
      ///    `VerdictVerrouillage`, « Résultat officiel indisponible » dans
      ///    `ConservationCourse.sansResultatOfficiel`, et « Modification du
      ///    champ » dans `c56_actualisation.champ_evolue`. Les fondre dans
      ///    l'énumération de conservation créerait la classification
      ///    parallèle que la consigne interdit ; les ignorer les rendrait
      ///    invisibles. On les PUBLIE donc par leur libellé.
      final Map<String, int> situations = <String, int>{};
      final Map<int, int> profondeursReussies = <int, int>{};
      final Map<int, int> profondeursTotales = <int, int>{};

      final Map<String, ResultatSimule<ResultatSimulationPari>>
          resultatsSimple = <String, ResultatSimule<ResultatSimulationPari>>{};
      final Map<String, ResultatSimule<ResultatSimulationPari>>
          resultatsQuinte = <String, ResultatSimule<ResultatSimulationPari>>{};

      int avecEtatComplet = 0;
      int avecResultat = 0;
      int identiques = 0;
      int champIdentiqueOrdreDifferent = 0;
      int nbAmplitudes = 0;
      int nbDeplaces = 0;
      int maxEcart = 0;
      int entrees = 0;
      int sorties = 0;
      double sommeEcart = 0.0;
      int nbMesures = 0;

      double sommeRangB = 0.0;
      double sommeRangS = 0.0;
      int nbRangMesurable = 0;

      final Map<ReferenceTemporelle, int> refs =
          <ReferenceTemporelle, int>{for (final ReferenceTemporelle r
              in ReferenceTemporelle.values) r: 0};

      //   Bornage : on n'analyse pas une base entière sans limite. 200 courses
      //   récentes suffisent à une statistique lisible, et le nombre examiné
      //   est AFFICHÉ — jamais présenté comme la totalité.
      final int limite = courses.length > 200 ? 200 : courses.length;

      for (int i = 0; i < limite; i++) {
        final _CourseCandidate c = courses[i];

        // ── 2.a Les quatre références, chacune avec sa disponibilité ───────
        final Map<ReferenceTemporelle, EtatPronostic?> quatre =
            await st.lireQuatreReferences(c.cleIdentite);
        for (final MapEntry<ReferenceTemporelle, EtatPronostic?> e
            in quatre.entries) {
          if (e.value != null) refs[e.key] = (refs[e.key] ?? 0) + 1;
        }

        final EtatPronostic? b = quatre[ReferenceTemporelle.iaInitialeT0];
        final EtatPronostic? s = quatre[ReferenceTemporelle.iaPmuT10];

        // ── 2.b Situation contractuelle — réutilise la qualification
        //     existante, aucune classification parallèle n'est créée.
        //
        //   ⚠️ `qualifierConservation` rend TOUJOURS un `ConservationCourse`
        //      (il ne rend jamais `null`) : un dossier illisible produit des
        //      décisions explicites, pas une absence d'objet.
        final ConservationCourse cc =
            await conservation.qualifierConservation(c.cleIdentite);
        final SituationComparaison? situation = cc.situation;
        if (situation == null) {
          situations['situation non qualifiable (course illisible)'] =
              (situations['situation non qualifiable (course illisible)'] ??
                      0) +
                  1;
        } else {
          situations[_libelle(situation)] =
              (situations[_libelle(situation)] ?? 0) + 1;
        }

        // ── 2.b.bis Les situations que `SituationComparaison` ne porte pas
        //     et que le modèle conserve AILLEURS. Les nommer est le seul
        //     moyen de les rendre visibles ; les inventer dans l'énumération
        //     de conservation serait une classification parallèle.
        final String cleVerrou = _libelleVerrou(cc.verrouillage);
        situations[cleVerrou] = (situations[cleVerrou] ?? 0) + 1;
        if (cc.sansResultatOfficiel) {
          const String cle = 'Résultat officiel indisponible';
          situations[cle] = (situations[cle] ?? 0) + 1;
        }
        if (await _champARemue(c.cleIdentite)) {
          const String cle = 'Modification du champ des partants';
          situations[cle] = (situations[cle] ?? 0) + 1;
        }

        // ── 2.c Disponibilité du résultat officiel ─────────────────────────
        final List<List<int>>? arrivee =
            st.arriveeOfficielle(c.cleCourse);

        if (b == null || s == null) {
          final String motif = b == null && s == null
              ? 'état IA initial et actualisé tous deux absents'
              : (b == null
                  ? 'état IA initial absent'
                  : 'aucune actualisation conservée');
          exclusions[motif] = (exclusions[motif] ?? 0) + 1;
          continue;
        }
        avecEtatComplet++;

        // ── 2.d Indicateurs de mouvement — ils ne demandent AUCUN résultat
        //     officiel : les exclure faute de résultat serait une confusion.
        final MouvementsClassement mv = st.mouvements(b, s);
        if (mv.identique) {
          identiques++;
        } else if (mv.champIdentique) {
          champIdentiqueOrdreDifferent++;
        }
        entrees += mv.entrees.length;
        sorties += mv.sorties.length;

        final AmplitudeVariations? amp = st.amplitudeVariations(b, s);
        if (amp != null) {
          nbAmplitudes++;
          nbDeplaces += amp.nbChevauxDeplaces;
          sommeEcart += amp.ecartMoyen;
          if (amp.ecartMaximal > maxEcart) maxEcart = amp.ecartMaximal;
        }

        // ── 2.e Résultat officiel ──────────────────────────────────────────
        if (arrivee == null || arrivee.isEmpty) {
          exclusions['résultat officiel indisponible'] =
              (exclusions['résultat officiel indisponible'] ?? 0) + 1;
          continue;
        }
        avecResultat++;

        // ── 2.f Performances par profondeur, sur la MÊME population ───────
        for (final int k in StatistiquesComparatives.kProfondeursPari) {
          final double? vB = st.indicateurTopN(arrivee, k)(b.classement);
          final double? vS = st.indicateurTopN(arrivee, k)(s.classement);
          if (vB == null || vS == null) continue;
          profondeursTotales[k] = (profondeursTotales[k] ?? 0) + 1;
          if (vS > vB) {
            profondeursReussies[k] = (profondeursReussies[k] ?? 0) + 1;
          }
        }

        // ── 2.g Rang moyen — indicateur IMPLÉMENTÉ et raccordé ici ─────────
        final int nonClasse = 99;
        final double? rmB =
            st.indicateurRangMoyen(arrivee, 3, nonClasse: nonClasse)(
                b.classement);
        final double? rmS =
            st.indicateurRangMoyen(arrivee, 3, nonClasse: nonClasse)(
                s.classement);
        if (rmB != null && rmS != null) {
          sommeRangB += rmB;
          sommeRangS += rmS;
          nbRangMesurable++;
        }

        // ── 2.h Mesure M1/M2/M3 — la même qui est contractuelle ────────────
        final MesuresM1M2M3? mesure = await st.mesurerPourCourse(
          cleIdentite: c.cleIdentite,
          cleCourse: c.cleCourse,
          P: st.indicateurTopN(arrivee, 3),
        );
        if (mesure != null) nbMesures++;

        // ── 2.i Simulations — règles explicites, mise identique ────────────
        final ResultatSimule<ResultatSimulationPari> simSimple =
            st.simulerPari(
          courseKey: c.cleCourse,
          libelleTypePari:
              StatistiquesComparatives.kLibellePariParProfondeur[1]!,
          selection: b.classement.take(1).toList(growable: false),
          miseParCourse: kMiseSimulation,
        );
        resultatsSimple[c.cleCourse] = simSimple;

        final ResultatSimule<ResultatSimulationPari> simQuinte =
            st.simulerPari(
          courseKey: c.cleCourse,
          libelleTypePari:
              StatistiquesComparatives.kLibellePariParProfondeur[5]!,
          selection: b.classement.take(5).toList(growable: false),
          miseParCourse: kMiseSimulation,
        );
        resultatsQuinte[c.cleCourse] = simQuinte;
      }

      // ── 3. Agrégation, sur populations IDENTIQUES ────────────────────────
      final Map<int, int> profondeurs = <int, int>{};
      for (final int k in StatistiquesComparatives.kProfondeursPari) {
        final int tot = profondeursTotales[k] ?? 0;
        final int reu = profondeursReussies[k] ?? 0;
        if (tot > 0) profondeurs[k] = reu;
      }

      final BilanSimulation bilanSimple = StatistiquesComparatives.agreger(
        libelleTypePari:
            StatistiquesComparatives.kLibellePariParProfondeur[1]!,
        miseParCourse: kMiseSimulation,
        resultats: resultatsSimple,
      );
      final BilanSimulation bilanQuinte = StatistiquesComparatives.agreger(
        libelleTypePari:
            StatistiquesComparatives.kLibellePariParProfondeur[5]!,
        miseParCourse: kMiseSimulation,
        resultats: resultatsQuinte,
      );

      if (!mounted) return;
      setState(() {
        _analyse = _AnalyseCohorte(
          nbCoursesConservees: courses.length,
          nbCoursesAvecEtatComplet: avecEtatComplet,
          nbCoursesAvecResultatOfficiel: avecResultat,
          exclusions: Map<String, int>.unmodifiable(exclusions),
          situations: Map<String, int>.unmodifiable(situations),
          profondeurs: Map<int, int>.unmodifiable(profondeurs),
          bilanSimpleGagnant: bilanSimple,
          bilanQuinte: bilanQuinte,
          nbPronosticsIdentiques: identiques,
          nbPronosticsChampIdentiqueOrdreDifferent:
              champIdentiqueOrdreDifferent,
          amplitudeMoyenne: nbAmplitudes > 0 ? sommeEcart / nbAmplitudes : null,
          amplitudeMaximale: nbAmplitudes > 0 ? maxEcart : null,
          nbAmplitudesMesurables: nbAmplitudes,
          nbChevauxDeplaces: nbDeplaces,
          nbEntrees: entrees,
          nbSorties: sorties,
          rangMoyenB: nbRangMesurable > 0
              ? sommeRangB / nbRangMesurable
              : null,
          rangMoyenS: nbRangMesurable > 0
              ? sommeRangS / nbRangMesurable
              : null,
          nbRangMoyenMesurable: nbRangMesurable,
          mesuresM1M2M3: nbMesures,
          referencePMU: Map<ReferenceTemporelle, int>.unmodifiable(refs),
          nbRefPmuT0: refs[ReferenceTemporelle.pmuT0] ?? 0,
          nbRefPmuT10: refs[ReferenceTemporelle.pmuT10] ?? 0,
        );
        _chargement = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _chargement = false;
        _erreur = 'Lecture impossible : $e';
      });
    }
  }

  /// Traduit `VerdictVerrouillage` en libellés contractuels.
  ///
  /// ⚠️ ARB-53 — `VerdictVerrouillage` porte désormais QUATRE valeurs, et
  ///    « retardée » n'est plus fusionnée avec « manquée ». La distinction est
  ///    statistiquement significative : un verrou posé en retard protège un
  ///    état B réel, un verrou manqué ne protège rien.
  static String _libelleVerrou(VerdictVerrouillage v) {
    switch (v) {
      case VerdictVerrouillage.poseNormale:
        return 'Clôture normale';
      case VerdictVerrouillage.poseRetardee:
        return 'Clôture retardée';
      case VerdictVerrouillage.manquee:
        return 'Clôture manquée (T−10 révolu sans verrou)';
      case VerdictVerrouillage.indeterminate:
        return 'Clôture indéterminée (aucun verrou conservé)';
    }
  }

  /// Le champ des partants a-t-il changé entre l'instantané et l'actualisation ?
  ///
  /// ⚠️ Lecture de `c56_actualisation.champ_evolue`, colonne écrite par
  ///    `persistance_actualisation_t0.dart` sous la forme `1` / `0`. `null`
  ///    (colonne absente) n'est PAS interprété comme « pas d'évolution » : on
  ///    répond `false` faute de pouvoir affirmer le contraire, et aucune
  ///    situation n'est alors revendiquée.
  Future<bool> _champARemue(String cleIdentite) async {
    final DepotSqlite? depot = _depot;
    if (depot == null) return false;
    final List<Map<String, Object?>> lignes =
        await depot.requeteBruteParametree(
      'SELECT a.champ_evolue FROM c56_actualisation a '
      'JOIN c56_pronostic_initial p ON p.id = a.id_pronostic_initial '
      'WHERE p.cle_identite = ? AND a.champ_evolue = 1 LIMIT 1',
      <Object?>[cleIdentite],
    );
    return lignes.isNotEmpty;
  }

  @override
  Widget build(BuildContext context) {
    if (_chargement) {
      return Container(
        margin: const EdgeInsets.only(top: 8),
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          color: _card,
          borderRadius: BorderRadius.circular(12),
        ),
        child: const Center(
          child: SizedBox(
            width: 22,
            height: 22,
            child: CircularProgressIndicator(strokeWidth: 2.4),
          ),
        ),
      );
    }
    if (_erreur != null) {
      return _cadre(
        titre: '🔬 Statistiques comparatives',
        enfants: <Widget>[
          Text(
            _erreur!,
            style: const TextStyle(color: Colors.white60, fontSize: 13),
          ),
        ],
      );
    }
    final _AnalyseCohorte a = _analyse!;
    if (a.nbCoursesConservees == 0) {
      return _cadre(
        titre: '🔬 Statistiques comparatives',
        enfants: <Widget>[
          const Text(
            'Aucun pronostic conservé sur cet appareil. Ces statistiques '
            'apparaîtront dès qu\'un pronostic aura été enregistré.',
            style: TextStyle(color: Colors.white60, fontSize: 13),
          ),
        ],
      );
    }

    return _cadre(
      titre: '🔬 Statistiques comparatives — IA initiale vs IA + PMU',
      enfants: <Widget>[
        _buildEffectifs(a),
        const SizedBox(height: 14),
        _buildReferences(a),
        const SizedBox(height: 14),
        _buildPerformances(a),
        const SizedBox(height: 14),
        _buildRangMoyen(a),
        const SizedBox(height: 14),
        _buildMouvements(a),
        const SizedBox(height: 14),
        _buildSituations(a),
        const SizedBox(height: 14),
        _buildSimulations(a),
        const SizedBox(height: 12),
        _buildAvertissement(),
      ],
    );
  }

  // ── Cadre général ─────────────────────────────────────────────────────────
  Widget _cadre({required String titre, required List<Widget> enfants}) {
    return Container(
      margin: const EdgeInsets.only(top: 8),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: _card,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: _gold.withValues(alpha: 0.28)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text(
            titre,
            style: const TextStyle(
              color: _gold,
              fontSize: 15,
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 12),
          ...enfants,
        ],
      ),
    );
  }

  Widget _sousTitre(String texte) => Padding(
        padding: const EdgeInsets.only(bottom: 7),
        child: Text(
          texte,
          style: const TextStyle(
            color: Colors.white70,
            fontSize: 13,
            fontWeight: FontWeight.w700,
          ),
        ),
      );

  Widget _ligne(String libelle, String valeur, {Color? couleur}) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 2.5),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Expanded(
              flex: 3,
              child: Text(
                libelle,
                style: const TextStyle(color: Colors.white54, fontSize: 12.5),
              ),
            ),
            Expanded(
              flex: 2,
              child: Text(
                valeur,
                textAlign: TextAlign.right,
                style: TextStyle(
                  color: couleur ?? Colors.white,
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ],
        ),
      );

  // ── Effectifs : la base de toute lecture honnête ───────────────────────────
  Widget _buildEffectifs(_AnalyseCohorte a) {
    final int examinees =
        a.nbCoursesConservees > 200 ? 200 : a.nbCoursesConservees;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        _sousTitre('Effectifs de la cohorte'),
        _ligne('Courses conservées', '${a.nbCoursesConservees}'),
        _ligne('Courses examinées (200 max)', '$examinees'),
        _ligne('Avec état IA initial ET actualisé',
            '${a.nbCoursesAvecEtatComplet}'),
        _ligne('Avec résultat officiel exploitable',
            '${a.nbCoursesAvecResultatOfficiel}'),
        if (a.exclusions.isNotEmpty) ...<Widget>[
          const SizedBox(height: 6),
          const Text(
            'Courses exclues, avec leur motif :',
            style: TextStyle(color: Colors.white54, fontSize: 12.5),
          ),
          for (final MapEntry<String, int> e in a.exclusions.entries)
            _ligne('· ${e.key}', '${e.value}',
                couleur: Colors.orange.shade300),
        ],
      ],
    );
  }

  // ── Les quatre références temporelles ─────────────────────────────────────
  Widget _buildReferences(_AnalyseCohorte a) {
    int n(ReferenceTemporelle r) => a.referencePMU[r] ?? 0;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        _sousTitre('Références temporelles disponibles'),
        _ligne('① IA initiale à T₀', '${n(ReferenceTemporelle.iaInitialeT0)}',
            couleur: Colors.lightBlueAccent),
        _ligne('② PMU à T₀', '${n(ReferenceTemporelle.pmuT0)}',
            couleur: a.nbRefPmuT0 == 0 ? Colors.white38 : Colors.tealAccent),
        _ligne('③ IA + PMU à T−10', '${n(ReferenceTemporelle.iaPmuT10)}',
            couleur: Colors.lightBlueAccent),
        _ligne('④ PMU à T−10', '${n(ReferenceTemporelle.pmuT10)}',
            couleur: a.nbRefPmuT10 == 0 ? Colors.white38 : Colors.tealAccent),
        if (a.nbRefPmuT0 == 0 || a.nbRefPmuT10 == 0)
          const Padding(
            padding: EdgeInsets.only(top: 5),
            child: Text(
              'Une référence PMU absente n\'est jamais remplacée par une '
              'référence plus récente, ni reconstruite à partir du pronostic.',
              style: TextStyle(color: Colors.white38, fontSize: 11.5),
            ),
          ),
      ],
    );
  }

  // ── Performances par profondeur ───────────────────────────────────────────
  Widget _buildPerformances(_AnalyseCohorte a) {
    final int base = a.nbCoursesAvecResultatOfficiel;
    if (base == 0) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          _sousTitre('Performances par profondeur de classement'),
          const Text(
            'Aucune course ne dispose d\'un résultat officiel : aucune '
            'performance ne peut être calculée. Ce n\'est pas un échec, '
            'c\'est une absence de donnée.',
            style: TextStyle(color: Colors.white38, fontSize: 12.5),
          ),
        ],
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        _sousTitre('Performances par profondeur — sur $base courses'),
        const Text(
          'Nombre de courses où le TOP k de l\'état actualisé fait mieux que '
          'le TOP k de l\'état initial. ⚠️ Un TOP5 n\'est PAS un Quinté+.',
          style: TextStyle(color: Colors.white38, fontSize: 11.5),
        ),
        const SizedBox(height: 7),
        for (final MapEntry<int, int> e in a.profondeurs.entries)
          _ligne('TOP ${e.key} mieux classé', '${e.value} / $base'),
        _ligne('Mesures M1 / M2 / M3 calculées', '${a.mesuresM1M2M3}'),
        const Padding(
          padding: EdgeInsets.only(top: 5),
          child: Text(
            'M2 = 0 est la CONSÉQUENCE MATHÉMATIQUE de λ = 0 (C = S), '
            'et non une mesure de l\'apport des coefficients externes.',
            style: TextStyle(color: Colors.white38, fontSize: 11.5),
          ),
        ),
      ],
    );
  }

  // ── Rang moyen : indicateur effectivement raccordé ─────────────────────────
  Widget _buildRangMoyen(_AnalyseCohorte a) {
    if (a.nbRangMoyenMesurable == 0) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          _sousTitre('Rang moyen du TOP3 dans l\'arrivée'),
          const Text(
            'Indisponible : aucun résultat officiel ne permet de classer les '
            'trois premiers chevaux.',
            style: TextStyle(color: Colors.white38, fontSize: 12.5),
          ),
        ],
      );
    }
    final double b = a.rangMoyenB!;
    final double s = a.rangMoyenS!;
    final String sens = s < b
        ? 'amélioration'
        : (s > b ? 'dégradation' : 'inchangé');
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        _sousTitre('Rang moyen du TOP3 dans l\'arrivée'),
        const Text(
          'Plus petit = meilleur. Un cheval non classé est pénalisé à 99, '
          'jamais noté 0.',
          style: TextStyle(color: Colors.white38, fontSize: 11.5),
        ),
        const SizedBox(height: 6),
        _ligne('IA initiale', b.toStringAsFixed(2)),
        _ligne('IA + PMU', s.toStringAsFixed(2)),
        _ligne('Évolution', sens,
            couleur: s < b
                ? Colors.lightGreenAccent
                : (s > b ? Colors.orangeAccent : Colors.white70)),
        _ligne('Courses mesurables', '${a.nbRangMoyenMesurable}'),
      ],
    );
  }

  // ── Mouvements de classement ──────────────────────────────────────────────
  Widget _buildMouvements(_AnalyseCohorte a) {
    final int n = a.nbCoursesAvecEtatComplet;
    if (n == 0) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          _sousTitre('Mouvements de classement'),
          const Text(
            'Indisponible : aucune course ne possède les deux états.',
            style: TextStyle(color: Colors.white38, fontSize: 12.5),
          ),
        ],
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        _sousTitre('Mouvements de classement — sur $n courses'),
        _ligne('Pronostics strictement identiques',
            '${a.nbPronosticsIdentiques}'),
        _ligne('Même champ, ordre différent',
            '${a.nbPronosticsChampIdentiqueOrdreDifferent}'),
        _ligne('Chevaux entrés', '${a.nbEntrees}'),
        _ligne('Chevaux sortis', '${a.nbSorties}'),
        if (a.nbAmplitudesMesurables > 0) ...<Widget>[
          _ligne('Amplitude moyenne des rangs',
              a.amplitudeMoyenne!.toStringAsFixed(2)),
          _ligne('Amplitude maximale', '${a.amplitudeMaximale}'),
          _ligne('Chevaux déplacés (total)', '${a.nbChevauxDeplaces}'),
          _ligne('Courses à amplitude mesurable',
              '${a.nbAmplitudesMesurables}'),
          const Padding(
            padding: EdgeInsets.only(top: 5),
            child: Text(
              '⚠️ Une amplitude mesure un DÉPLACEMENT, pas une amélioration. '
              'Une montée et une descente de même grandeur comptent pareil.',
              style: TextStyle(color: Colors.white38, fontSize: 11.5),
            ),
          ),
        ],
      ],
    );
  }

  // ── Situations contractuelles ─────────────────────────────────────────────
  Widget _buildSituations(_AnalyseCohorte a) {
    if (a.situations.isEmpty) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        _sousTitre('Situations contractuelles rencontrées'),
        for (final MapEntry<String, int> e in a.situations.entries)
          _ligne('· ${e.key}', '${e.value}'),
      ],
    );
  }

  static String _libelle(SituationComparaison s) {
    switch (s) {
      case SituationComparaison.analyseAvecEvolution:
        return 'Évolution du classement';
      case SituationComparaison.analyseSansEvolution:
        return 'Pronostic sans évolution';
      case SituationComparaison.sansDonneesPmu:
        return 'Données PMU indisponibles';
      case SituationComparaison.actualisationNonRealisee:
        return 'Actualisation non réalisée';
      case SituationComparaison.verrouillageNormal:
        return 'Verrouillage (voir état du verrou)';
      case SituationComparaison.courseAnnulee:
        return 'Course annulée';
    }
  }

  // ── Simulations : jamais présentées comme des gains encaissés ─────────────
  Widget _buildSimulations(_AnalyseCohorte a) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        _sousTitre('Simulation comparative (mise ${kMiseSimulation.toStringAsFixed(2)} €/course)'),
        const Text(
          '⚠️ SIMULATION, pas un gain encaissé. Aucun de ces paris n\'a '
          'forcément été joué. Les montants proviennent des rapports '
          'officiellement publiés et du moteur unique de résolution.',
          style: TextStyle(color: Colors.orangeAccent, fontSize: 11.5),
        ),
        const SizedBox(height: 8),
        _buildBilan('Simple Gagnant (TOP1)', a.bilanSimpleGagnant),
        const SizedBox(height: 10),
        _buildBilan('Quinté+ (TOP5) — type explicite', a.bilanQuinte),
      ],
    );
  }

  Widget _buildBilan(String titre, BilanSimulation? b) {
    if (b == null || !b.estExploitable) {
      final String motif = b == null
          ? 'non calculé'
          : (b.motifsExclusion.keys.firstOrNull ??
              'aucune course simulable');
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text(
            titre,
            style: const TextStyle(
              color: Colors.white70,
              fontSize: 12.5,
              fontWeight: FontWeight.w700,
            ),
          ),
          Padding(
            padding: const EdgeInsets.only(top: 3, left: 6),
            child: Text(
              'Indisponible : $motif',
              style: const TextStyle(color: Colors.white38, fontSize: 12),
            ),
          ),
        ],
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Text(
          titre,
          style: const TextStyle(
            color: Colors.white70,
            fontSize: 12.5,
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 3),
        _ligne('Courses simulables',
            '${b.nbCoursesSimulables} / ${b.nbCoursesExaminees}'),
        _ligne('Gagnantes', '${b.nbGagnantes}'),
        _ligne('Perdantes', '${b.nbPerdantes}'),
        if (b.nbRemboursees > 0)
          _ligne('Remboursées', '${b.nbRemboursees}'),
        _ligne('Mises simulées', '${b.misesEngagees.toStringAsFixed(2)} €'),
        _ligne('Montant reversé', '${b.montantReverse.toStringAsFixed(2)} €'),
        _ligne(
          'ROI simulé',
          b.roi == null ? '—' : '${(b.roi! * 100).toStringAsFixed(1)} %',
          couleur: (b.roi ?? 0) >= 0
              ? Colors.lightGreenAccent
              : Colors.orangeAccent,
        ),
        if (b.motifsExclusion.isNotEmpty)
          for (final MapEntry<String, int> e in b.motifsExclusion.entries)
            _ligne('· exclu : ${e.key}', '${e.value}',
                couleur: Colors.orange.shade300),
      ],
    );
  }

  Widget _buildAvertissement() {
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.04),
        borderRadius: BorderRadius.circular(9),
      ),
      child: const Text(
        'Ces statistiques comparatives sont distinctes des statistiques '
        'historiques ci-dessus, qui gardent leurs propres calculs. Elles '
        'n\'influencent ni l\'apprentissage, ni les poids, ni les seuils de '
        'l\'IA. λ = 0 : l\'état IA + PMU et l\'état de contrôle sont le même '
        'état mathématique.',
        style: TextStyle(color: Colors.white38, fontSize: 11.5),
        textAlign: TextAlign.center,
      ),
    );
  }
}
