// ═══════════════════════════════════════════════════════════════════════════
//  PC-11 — PANNEAU D'INFÉRENCE DU LABORATOIRE IA
//
//  ★ RACCORDEMENT EFFECTIF : avant lui, le Laboratoire comparait deux
//    réglages sans dire si l'écart dépassait le hasard. `grep` sur
//    « intervalle | bootstrap | surapprentissage | IC 95 » rendait 0 dans
//    `simulation_service.dart` et `simulation_models.dart`.
//
//  CE QUE CE PANNEAU PUBLIE, ET DANS QUEL ORDRE
//    ① l'intervalle de confiance de la performance, par bootstrap à graine
//      FIXE (deux exécutions rendent le même résultat) ;
//    ② la comparaison appariée entre deux modes — la SEULE forme qui
//      réponde à « A est-il meilleur que B » sans confondre l'effet du
//      réglage avec l'effet du corpus ;
//    ③ le contrôle de surapprentissage, sélection contre période indépendante ;
//    ④ le niveau corrigé (Bonferroni) quand plusieurs comparaisons sont faites.
//
//  ⚠️ CE PANNEAU NE MODIFIE RIEN : ni multiplicateur (1,00 reste neutre), ni
//     seuil, ni poids, ni apprentissage. Il mesure, il ne décide pas.
// ═══════════════════════════════════════════════════════════════════════════

import 'package:flutter/material.dart';

import '../../data/connaissances/_adapters/depot_sqlite.dart' show DepotSqlite;
import '../../data/connaissances/_adapters/pont_elo.dart' show PontElo;
import '../../services/laboratoire/agenceur_cohorte_pc19.dart';
import '../../services/laboratoire/decoupage_selection_pc11.dart';
import '../../services/laboratoire/matrice_trois_modes_quatre_references.dart';
import '../../services/laboratoire/outils_statistiques_pc11.dart';
import '../../services/statistiques_comparatives.dart'
    show ReferenceTemporelle;

class PanneauInferencePc11 extends StatefulWidget {
  const PanneauInferencePc11({super.key, this.limite = 200});

  final int limite;

  @override
  State<PanneauInferencePc11> createState() => _PanneauInferencePc11State();
}

class _PanneauInferencePc11State extends State<PanneauInferencePc11> {
  static const Color _card = Color(0xFF111F30);
  static const Color _or = Color(0xFFFFD700);
  static const Color _gris = Colors.white54;

  bool _lance = false;
  bool _chargement = false;
  CohorteTroisModes? _cohorte;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _charger());
  }

  Future<void> _charger() async {
    if (_lance) return;
    _lance = true;
    final DepotSqlite? depot = PontElo.instance.depotPourSauvegarde;
    if (depot == null) {
      if (!mounted) return;
      setState(() => _cohorte = const CohorteTroisModes.indisponible(
          kMotifAgenceurDepotIndisponible));
      return;
    }
    setState(() => _chargement = true);
    final CohorteTroisModes c =
        await lireCohorteTroisModes(depot: depot, limite: widget.limite);
    if (!mounted) return;
    setState(() {
      _chargement = false;
      _cohorte = c;
    });
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(top: 16),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: _card,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: _or.withValues(alpha: 0.3)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          const Text('📐 Inférence statistique (PC-11)',
              style: TextStyle(
                  color: _or, fontSize: 14, fontWeight: FontWeight.w600)),
          const SizedBox(height: 4),
          const Text(
            'Intervalles de confiance, comparaisons appariées, contrôle de '
            'surapprentissage. Aucun seuil, aucun multiplicateur, aucun '
            'poids n\'est modifié.',
            style: TextStyle(color: _gris, fontSize: 11),
          ),
          const SizedBox(height: 10),
          if (_chargement)
            const Row(children: <Widget>[
              SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(strokeWidth: 2)),
              SizedBox(width: 10),
              Text('Mesure en cours…',
                  style: TextStyle(color: _gris, fontSize: 12)),
            ])
          else if (_cohorte == null)
            const Text('En attente de la cohorte.',
                style: TextStyle(color: _gris, fontSize: 12))
          else
            _corps(_cohorte!),
        ],
      ),
    );
  }

  Widget _corps(CohorteTroisModes c) {
    if (!c.estDisponible || c.estVide) {
      return Text(
        'Indisponible (${c.motifIndisponibilite ?? "cohorte vide"}). '
        'Aucun intervalle n\'est inventé.',
        style: const TextStyle(color: Colors.orangeAccent, fontSize: 12),
      );
    }

    // ── ① Performance par mode : payés du TOP 3, une valeur PAR COURSE ─────
    //
    //   ⚠️ L'unité est la COURSE, pas le partant : ce sont les courses qui
    //      sont indépendantes entre elles. Prendre les partants comme unités
    //      surestimerait la précision (pseudo-réplication).
    final Map<ModePronostic, List<double>> parMode =
        <ModePronostic, List<double>>{};
    for (final ModePronostic mode in ModePronostic.values) {
      final List<double> vals = <double>[];
      for (final CourseMatrice cc in c.courses) {
        final CaseMatrice? cs =
            cc.matrice.caseDe(mode, ReferenceTemporelle.iaInitialeT0);
        final int? p = cs?.payesDansTop3;
        if (p == null) continue;
        vals.add(p.toDouble());
      }
      parMode[mode] = vals;
    }

    final List<double> iaSeule = parMode[ModePronostic.iaInitiale]!;

    final IntervalleConfiance icIa =
        intervalleConfianceMoyenne(observations: iaSeule);

    // ── ② Comparaison appariée IA seule vs IA+PMU, MÊMES courses ───────────
    //
    //   ⚠️ On n'apparie QUE les courses où les DEUX modes sont évalués :
    //      comparer des listes de longueurs différentes mesurerait l'effet
    //      du corpus, pas l'effet du PMU.
    // ★ AUDIT 24/12/2026 — MANDAT RÉSIDUEL, CONSTAT A11.
    //   AVANT : `a` recevait l'IA initiale et `b` l'IA+PMU, donc
    //   `ecartMoyen = a − b` valait IA − (IA+PMU), alors que le libellé
    //   affiché annonçait « IA+PMU − IA » : les deux conventions étaient
    //   OPPOSÉES. Une amélioration (plus de payés dans le TOP 3) donnait un
    //   écart NÉGATIF présenté comme « IA+PMU − IA ».
    //   Correction : on présente les séries dans l'ordre du libellé.
    //   `a` = IA + PMU (T−10), `b` = IA seule (T₀) ⇒ `ecartMoyen = a − b`
    //   = IA+PMU − IA, exactement ce qu'annonce l'affichage, et le sens
    //   favorable est positif pour « payés dans le TOP 3 ».
    final List<double> a = <double>[];
    final List<double> b = <double>[];
    for (final CourseMatrice cc in c.courses) {
      final CaseMatrice? c1 =
          cc.matrice.caseDe(ModePronostic.iaInitiale, ReferenceTemporelle.iaInitialeT0);
      final CaseMatrice? c2 =
          cc.matrice.caseDe(ModePronostic.iaPmu, ReferenceTemporelle.iaPmuT10);
      final int? p1 = c1?.payesDansTop3;
      final int? p2 = c2?.payesDansTop3;
      if (p1 == null || p2 == null) continue;
      a.add(p2.toDouble()); // IA + PMU (T−10)
      b.add(p1.toDouble()); // IA seule (T₀)
    }
    // ★ AUDIT 24/12/2026 — MANDAT RÉSIDUEL, CONSTAT A12.
    //   COHÉRENCE DES VERDICTS AVEC LA FAMILLE DE COMPARAISONS.
    //
    //   AVANT : la section ④ publiait le niveau corrigé de Bonferroni
    //   (98,33 % pour 3 réglages comparés deux à deux), mais l'intervalle qui
    //   PORTE LE VERDICT de ② (« Écart ÉTABLI ») était calculé à 95 % nominal.
    //   Le lecteur voyait donc un intervalle corrigé annoncé en ④ et une
    //   conclusion rendue sur un intervalle NON corrigé en ②, sans que rien
    //   ne le signale : deux niveaux de confiance coexistaient pour la même
    //   conclusion.
    //
    //   CORRECTION : l'intervalle de l'écart est désormais calculé au niveau
    //   `niveauConfianceCorrige` de la famille réellement comparée (3 modes de
    //   la matrice ⇒ 3 paires), et le niveau employé est AFFICHÉ tel quel
    //   (`intervalleEcart.niveau`). Aucun protocole nouveau n'est inventé :
    //   même bootstrap, même graine, même effectif minimal, mêmes quantiles
    //   empiriques ; seul le niveau déjà publié en ④ est réellement consommé.
    final ComparaisonAppariee comparaison = comparerApparie(
      a: a,
      b: b,
      niveau: _bonf(3).niveauConfianceCorrige,
    );

    // Niveau réellement employé par l'intervalle qui porte le verdict : lu
    // sur l'intervalle lui-même quand il est disponible, sinon le niveau
    // corrigé de la famille (cas « non calculable », où aucune conclusion
    // n'est de toute façon rendue).
    final double niveauVerdict =
        (comparaison.intervalleEcart != null &&
                comparaison.intervalleEcart!.estDisponible)
            ? comparaison.intervalleEcart!.niveau
            : _bonf(3).niveauConfianceCorrige;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        _titre('① Intervalle de confiance — IA seule, IA T₀'),
        _ligne('Courses mesurées', '${icIa.effectif}'),
        if (icIa.estDisponible) ...<Widget>[
          _ligne('Moyenne des payés du TOP 3',
              '${icIa.moyenne!.toStringAsFixed(3)} / 3'),
          _ligne(
              'IC ${(icIa.niveau * 100).toStringAsFixed(0)} % (brut, non corrigé)',
              '[${icIa.borneBasse!.toStringAsFixed(3)} ; '
                  '${icIa.borneHaute!.toStringAsFixed(3)}]'),
          _ligne('Largeur de l\'intervalle', icIa.largeur!.toStringAsFixed(3)),
          const SizedBox(height: 4),
          Text('Graine fixe : ${icIa.graine} — deux exécutions rendent '
              'le même intervalle.',
              style: const TextStyle(color: _gris, fontSize: 10.5)),
        ] else
          Text(
            'Non calculable : ${_motif(icIa.motifIndisponibilite!)} '
            '(effectif ${icIa.effectif}, minimum $kEffectifMinimalPc11).',
            style: const TextStyle(color: Colors.orangeAccent, fontSize: 11),
          ),
        const SizedBox(height: 12),
        _titre('② Comparaison appariée — IA seule contre IA + PMU'),
        if (comparaison.estDisponible) ...<Widget>[
          _ligne('Paires comparables', '${comparaison.nbPaires}'),
          _ligne('Écart moyen (IA+PMU − IA)',
              comparaison.ecartMoyen!.toStringAsFixed(3)),
          if (comparaison.intervalleEcart != null &&
              comparaison.intervalleEcart!.estDisponible)
            _ligne(
                'IC ${(comparaison.intervalleEcart!.niveau * 100).toStringAsFixed(1)} % de l\'écart',
                '[${comparaison.intervalleEcart!.borneBasse!.toStringAsFixed(3)} ; '
                    '${comparaison.intervalleEcart!.borneHaute!.toStringAsFixed(3)}]'),
          // ★ AUDIT 24/12/2026 — CONSTAT A11, compteurs alignés sur les séries.
          //   Désormais `a` = IA+PMU et `b` = IA seule : `nbFoisAMeilleur`
          //   compte les courses où IA+PMU fait mieux, `nbFoisBMeilleur` celles
          //   où l'IA seule fait mieux. Le libellé et les valeurs sont dans le
          //   MÊME ordre qu'avant (IA seule en premier, comme la ligne
          //   ci-dessus), donc les nombres restent ceux attendus par le lecteur.
          _ligne('IA meilleure / IA+PMU meilleure / égalités',
              '${comparaison.nbFoisBMeilleur} / '
                  '${comparaison.nbFoisAMeilleur} / ${comparaison.nbEgalites}'),
          // ★ AUDIT 24/12/2026 — CONSTAT A12 : le niveau qui PORTE le verdict
          //   est dit explicitement, et distingué du niveau nominal 95 %.
          //   « brut » = ce que donnerait un intervalle non corrigé ;
          //   « corrigé » = le niveau de la famille réellement comparée.
          _ligne(
              'Niveau du verdict (corrigé, m=${_bonf(3).nbComparaisons})',
              '${(niveauVerdict * 100).toStringAsFixed(2)} %'),
          _ligne('Niveau nominal (brut, non corrigé)', '95.00 %'),
          const SizedBox(height: 4),
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: comparaison.ecartEtabli
                  ? const Color(0xFF1B3A2B)
                  : Colors.white.withValues(alpha: 0.04),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Text(
              comparaison.ecartEtabli
                  ? 'Écart ÉTABLI : l\'intervalle exclut zéro.'
                  : 'Écart NON établi : l\'intervalle contient zéro. '
                      'Cela ne prouve PAS l\'égalité — cela dit que ce corpus '
                      'ne permet pas de conclure.',
              style: TextStyle(
                color: comparaison.ecartEtabli
                    ? const Color(0xFF4CAF7D)
                    : Colors.orangeAccent,
                fontSize: 11,
              ),
            ),
          ),
        ] else
          Text(
            'Non calculable : ${_motif(comparaison.motifIndisponibilite!)}.',
            style: const TextStyle(color: Colors.orangeAccent, fontSize: 11),
          ),
        const SizedBox(height: 12),
        _titre('③ Contrôle de surapprentissage'),
        // ★ PC-11 ③ — LE CONTRÔLE EST MAINTENANT CALCULÉ, ET NON PLUS DÉCRIT.
        //
        //   Avant : un texte statique expliquant qu'il faudrait deux périodes.
        //   Le CALCUL existait déjà (`controlerSurapprentissage`) mais n'était
        //   jamais appelé, faute de découpage. Le découpage est désormais
        //   construit par `decouperParDateDeRupture` (chronologique, par médiane
        //   des journées distinctes), et le calcul est enfin exécuté.
        //
        //   S'il n'y a pas de découpage honnête, on ne fabrique RIEN : le motif
        //   du refus est affiché tel quel.
        // ★ PC-15 / BL2-A04 — LIMITE MÉTHODOLOGIQUE DITE À L'ÉCRAN.
        //
        //   Le contrôle existe et il est calculé (③). Ce qui manquait était sa
        //   LIMITE : il est calculé sur des poids qui ont DÉJÀ appris sur ce
        //   corpus. Un découpage chronologique appliqué APRÈS que les variantes
        //   ont été choisies ne constitue donc PAS une confirmation scientifique
        //   indépendante — il mesure la stabilité d'un réglage, rien de plus.
        //   Sans cette phrase, « surapprentissage NON établi » se lit à tort
        //   comme une preuve d'absence de surapprentissage.
        const _AvertissementMethodologiquePc11(),
        const SizedBox(height: 8),
        _blocSurapprentissage(c),
        const SizedBox(height: 12),
        _titre('④ Comparaisons multiples'),
        // ⚠️ DEUX grandeurs distinctes, et le libellé le dit :
        //    α (seuil de significativité) DIMINUE avec la correction,
        //    1 − α (niveau de confiance) AUGMENTE. Les confondre était le
        //    défaut corrigé le 14/12/2026 : l'ancienne fonction rendait
        //    0,50 pour toute entrée, donc aucune correction.
        _ligne('α nominal (seuil)', '0,0500'),
        _ligne('Comparaisons pour 3 réglages',
            '${nbComparaisonsPaireADeux(3)}'),
        _ligne('α corrigé (Bonferroni)',
            _bonf(3).alphaCorrige.toStringAsFixed(5)),
        _ligne('Niveau de confiance correspondant',
            '${(_bonf(3).niveauConfianceCorrige * 100).toStringAsFixed(2)} %'),
        if (!_bonf(3).estComplete)
          _ligne('Réserve', 'plancher : correction INCOMPLÈTE'),
        const SizedBox(height: 4),
        const Text(
          'α diminue avec la correction, le niveau de confiance augmente : ce '
          'ne sont pas les mêmes grandeurs. Sans correction, comparer '
          'plusieurs réglages finit toujours par produire un « gagnant » qui '
          'n\'est que du bruit.',
          style: TextStyle(color: _gris, fontSize: 10.5),
        ),
        const SizedBox(height: 12),
        Divider(color: Colors.white12),
        const Text(
          'Multiplicateur neutre : 1,00 — scénarios historiques préservés : '
          '1,40 / 1,30 / 0,00. Aucun n\'est écrit dans l\'apprentissage.',
          style: TextStyle(color: _gris, fontSize: 10.5),
        ),
      ],
    );
  }

  /// PC-11 ③ — contrôle de surapprentissage, réellement calculé.
  ///
  /// La mesure transportée est la MÊME que celle des sections ① et ② : les
  /// payés du TOP 3 par course, pour le mode ① « IA initiale » sur la
  /// référence `iaInitialeT0`. Aucune grandeur nouvelle n'est inventée, et
  /// aucune performance n'est recalculée : on réutilise `payesDansTop3` déjà
  /// produit par la matrice.
  Widget _blocSurapprentissage(CohorteTroisModes c) {
    final List<ObservationDatee> datees = <ObservationDatee>[];
    for (final CourseMatrice cc in c.courses) {
      final CaseMatrice? cs =
          cc.matrice.caseDe(ModePronostic.iaInitiale, ReferenceTemporelle.iaInitialeT0);
      final int? p = cs?.payesDansTop3;
      if (p == null) continue;
      datees.add(ObservationDatee(
        date: dateDepuisCleIdentite(cc.cleIdentite),
        valeur: p.toDouble(),
      ));
    }

    final DecoupageTemporal d = decouperParDateDeRupture(datees);
    if (!d.estDisponible) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text(
            'Non calculable : ${_motifDecoupage(d.motifIndisponibilite!)}. '
            'Aucun découpage de secours n\'est tenté : un contrôle de '
            'surapprentissage calculé sur un découpage douteux serait pire que '
            'pas de contrôle.',
            style: const TextStyle(color: Colors.orangeAccent, fontSize: 11),
          ),
          if (d.nbDatesDistinctes > 0)
            Text('Journées distinctes disponibles : ${d.nbDatesDistinctes}',
                style: const TextStyle(color: _gris, fontSize: 10.5)),
        ],
      );
    }

    final ControleSurapprentissage ctrl = controlerSurapprentissage(
      performanceSelection: d.selection,
      performanceIndependante: d.independante,
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        _ligne('Date de rupture', _dateCourte(d.dateRupture!)),
        _ligne('Période de sélection (avant)', '${d.nbSelection} courses'),
        _ligne('Période indépendante (à partir de)', '${d.nbIndependante} courses'),
        if (ctrl.estDisponible) ...<Widget>[
          _ligne('Performance sélection', ctrl.performanceSelection!.toStringAsFixed(3)),
          _ligne('Performance indépendante', ctrl.performanceIndependante!.toStringAsFixed(3)),
          _ligne('Écart (sélection − indépendante)', ctrl.ecart!.toStringAsFixed(3)),
          if (ctrl.intervalleEcart != null && ctrl.intervalleEcart!.estDisponible)
            _ligne(
                'IC 95 % de l\'écart (brut, non corrigé)',
                '[${ctrl.intervalleEcart!.borneBasse!.toStringAsFixed(3)} ; '
                    '${ctrl.intervalleEcart!.borneHaute!.toStringAsFixed(3)}]'),
          const SizedBox(height: 4),
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: ctrl.surapprentissageEtabli
                  ? const Color(0xFF3A2A1B)
                  : Colors.white.withValues(alpha: 0.04),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Text(
              ctrl.surapprentissageEtabli
                  ? 'Surapprentissage ÉTABLI : l\'intervalle de l\'écart exclut '
                      'zéro par le bas, la période de sélection est '
                      'significativement plus favorable.'
                  : 'Surapprentissage NON établi : l\'intervalle de l\'écart '
                      'contient zéro. Cela ne prouve PAS son absence — cela dit '
                      'que ce corpus ne permet pas de le démontrer.',
              style: TextStyle(
                color: ctrl.surapprentissageEtabli
                    ? const Color(0xFFFFB300)
                    : Colors.orangeAccent,
                fontSize: 11,
              ),
            ),
          ),
        ] else
          Text(
            'Découpage obtenu mais contrôle indisponible : '
            '${_motif(ctrl.motifIndisponibilite!)}.',
            style: const TextStyle(color: Colors.orangeAccent, fontSize: 11),
          ),
        const SizedBox(height: 4),
        const Text(
          'Le découpage est CHRONOLOGIQUE : la rupture est la médiane des '
          'journées distinctes, donc aucune journée n\'est coupée en deux et '
          'aucune course du jour de rupture n\'entre dans la sélection.',
          style: TextStyle(color: _gris, fontSize: 10.5),
        ),
      ],
    );
  }

  static String _dateCourte(DateTime d) =>
      '${d.day.toString().padLeft(2, '0')}/${d.month.toString().padLeft(2, '0')}/${d.year}';

  static String _motifDecoupage(String m) {
    switch (m) {
      case kMotifDecoupageDateIllisible:
        return 'une clé d\'identité ne porte pas de date valide';
      case kMotifDecoupageUneSeuleDate:
        return 'toutes les courses tombent le même jour';
      case kMotifDecoupageEffectifInsuffisant:
        return 'une des deux périodes est trop petite (minimum $kEffectifMinimalPc11)';
      case kMotifDecoupageAucuneObservation:
        return 'aucune course évaluable';
      default:
        return m;
    }
  }

  /// Correction de Bonferroni pour [nbReglages] réglages comparés deux à deux.
  CorrectionBonferroni _bonf(int nbReglages) =>
      corrigerBonferroni(nbComparaisons: nbComparaisonsPaireADeux(nbReglages));

  Widget _titre(String t) => Padding(        padding: const EdgeInsets.only(bottom: 4),
        child: Text(t,
            style: const TextStyle(
                color: _or, fontSize: 12, fontWeight: FontWeight.w600)),
      );

  Widget _ligne(String label, String valeur) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 2),
        child: Row(
          children: <Widget>[
            Expanded(
                child: Text(label,
                    style: const TextStyle(color: _gris, fontSize: 11.5))),
            Text(valeur,
                style: const TextStyle(color: Colors.white, fontSize: 11.5)),
          ],
        ),
      );

  static String _motif(String m) {
    switch (m) {
      case kMotifEffectifInsuffisant:
        return 'effectif insuffisant';
      case kMotifSeriesNonAppariables:
        return 'séries non appariables';
      case kMotifAucuneObservation:
        return 'aucune observation';
      default:
        return m;
    }
  }
}

/// ★ PC-15 / BL2-A04 — AVERTISSEMENT MÉTHODOLOGIQUE PERMANENT DU PANNEAU.
///
/// Texte VOLONTAIREMENT visible, non repliable : il conditionne la lecture de
/// tout ce qui suit. Il ne modifie aucun calcul, aucun seuil, aucun poids.
class _AvertissementMethodologiquePc11 extends StatelessWidget {
  const _AvertissementMethodologiquePc11();

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(8),
      decoration: BoxDecoration(
        color: const Color(0xFF1A1F2E),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: Colors.white.withValues(alpha: 0.12)),
      ),
      child: const Text(
        'LIMITE À LIRE AVANT TOUT CHIFFRE — les poids de production ont DÉJÀ '
        'appris sur ce corpus. Les mesures de ce panneau sont donc '
        'RÉTROSPECTIVES : elles décrivent le passé, elles ne prédisent rien. '
        'Un découpage chronologique effectué APRÈS que les variantes ont été '
        'choisies ne constitue PAS une confirmation scientifique indépendante : '
        'il mesure la STABILITÉ d\'un réglage, il ne le valide pas. '
        '« Surapprentissage NON établi » signifie seulement que ce corpus ne '
        'permet pas de le démontrer — jamais que son absence est prouvée.',
        style: TextStyle(color: Colors.white60, fontSize: 10.5, height: 1.35),
      ),
    );
  }
}
