// ═══════════════════════════════════════════════════════════════════════════
//  CHANTIER 56 / LOT 3 / É8 — FENÊTRE EXPLICATIVE D'UNE AURA
// ═══════════════════════════════════════════════════════════════════════════
///
///  §18 — EXIGENCES DE FORME
///  ────────────────────────
///   • croix ROUGE de fermeture en HAUT À DROITE ;
///   • DÉFILEMENT VERTICAL ;
///   • présentation claire, adaptée à la quantité d'informations disponible.
///
///  §19 — CONTENU EXIGÉ
///  ───────────────────
///   • identité de la course ;
///   • numéro du cheval — **et son nom**. ⚠️ Voir la réserve ci-dessous ;
///   • classement IA initial et classement IA + PMU ;
///   • RANG INITIAL RÉEL parmi tous les partants, RANG ACTUALISÉ RÉEL ;
///   • anciens et nouveaux scores ;
///   • variations de classement ;
///   • DATES ET HEURES RÉELLES des changements ;
///   • informations ayant réellement provoqué les évolutions ;
///   • anciennes et nouvelles valeurs pertinentes ;
///   • justifications DÉMONTRÉES ;
///   • TRANSITIONS SUCCESSIVES ;
///   • état actuel du verrouillage.
///
///  ── RÉSERVE §20 LEVÉE : LE NOM DU CHEVAL EST DÉSORMAIS AFFICHÉ ───────────
///
///  `[MESURÉ]` `ChampT0` (`instantane_t0.dart:215`) ne conserve que
///  `numerosAnalyses`, `nombrePartants`, `numerosNonPartants` : aucune des huit
///  tables `c56_*` ne porte de nom de partant, et §20 interdit de les modifier
///  pour dupliquer une information déjà conservée ailleurs.
///
///  Le nom n'est donc PAS relu dans `c56_*`. Il est relu dans l'infrastructure
///  nominative EXISTANTE : la table permanente `observations`, type
///  `composition_course`, via `CorpusPerformancesService.chargerComposition()`
///  (`corpus_performances.dart:164`), exactement le mécanisme qui alimente le
///  repli de production de `zone_turf_service.dart:3630`.
///
///  Le rapprochement repose sur les TROIS composantes de l'identité
///  authentique — date officielle, numéro de réunion, numéro de course — puis
///  sur le NUMÉRO du cheval. Jamais sur le numéro seul.
///
///  ⚠️ Le nom est une information de PRÉSENTATION. Il n'entre dans aucun
///     score, aucun classement, aucune confiance, aucune aura, aucun
///     apprentissage. Il est résolu APRÈS la projection, à l'ouverture de la
///     fenêtre, et n'est jamais transmis au service de projection.
///
///  ⚠️ Absence de composition ⇒ affichage littéral « Nom indisponible ». On
///     n'invente rien, et on ne lance aucune récupération rétroactive.
///
///  ── CE QUE CETTE FENÊTRE NE FAIT PAS ─────────────────────────────────────
///
///  §18 : « Ne pas déclencher automatiquement une modification de pari lors de
///  la consultation d'une aura. » Cette fenêtre est en LECTURE STRICTE : elle
///  n'écrit rien, ne modifie aucun pari, et ne change aucun état de l'écran
///  appelant.
///
///  §19 : « Ne pas se contenter d'afficher “amélioration” ou “dégradation” sans
///  justification. » Chaque transition affiche donc : le `MotifAura` en clair
///  (texte de `libelleMotifAura`), l'ajustement PROPRE mesuré, les deux scores
///  bruts et le rang.
// ═══════════════════════════════════════════════════════════════════════════
library;

import 'package:flutter/material.dart';

import '../../data/connaissances/_adapters/pont_elo.dart';
import '../../data/connaissances/_services/corpus_performances.dart';
import '../../services/conservation_comparative_t0.dart'
    show SituationComparaison;
import '../../services/projection_pronostics_pmu.dart';
import 'aura_cheval.dart';
// ★ CHANTIER 56 / LOT 3 / É9 — BRIQUE 3 : consultation des archives.
import 'consultation_conservation.dart';

/// Libellé affiché lorsqu'aucune composition authentique n'est conservée pour
/// la course du cheval. **Littéral imposé** : on n'invente aucun nom, et on ne
/// laisse pas un blanc qui se lirait comme un défaut d'affichage.
const String kNomIndisponible = 'Nom indisponible';

/// Compose le titre d'un cheval : `Cheval n° 13 — NOM` ou
/// `Cheval n° 13 — Nom indisponible`.
///
/// Fonction PURE : aucune lecture de dépôt, aucun accès réseau. Elle est
/// exposée pour que la règle « jamais de nom inventé » soit vérifiable sans
/// monter d'interface.
String composerTitreCheval({
  required String numero,
  String? nom,
}) {
  final String propre = (nom ?? '').trim();
  return 'Cheval n° $numero — '
      '${propre.isEmpty ? kNomIndisponible : propre}';
}

/// La fenêtre explicative d'un cheval.
///
/// Construite sur [`ExplicationCheval`] — donc sur les données réellement
/// conservées dans `c56_*`, relues par `ProjectionPronosticsService`.
class FenetreExplicationAura extends StatelessWidget {
  const FenetreExplicationAura({
    super.key,
    required this.explication,
    this.titreCourse,
    this.situation,
    this.nomCheval,
    this.cleIdentite,
  });

  /// ★ É9 / BRIQUE 3 — clé d'identité authentique de la course.
  ///
  /// Elle permet à la fenêtre de publier la qualification de CONSERVATION
  /// (`ConservationComparativeT0`) en plus de l'historique des transitions.
  /// `null` ⇒ la fenêtre n'affiche que ce qu'elle savait déjà afficher : aucune
  /// section n'est inventée, et aucune n'est cassée.
  final String? cleIdentite;

  /// L'explication complète, ou `null` si aucune transition n'est conservée.
  final ExplicationCheval? explication;

  /// Identité de la course telle que l'écran la connaît (`R{n}C{n} — date`).
  /// Purement descriptive : elle ne participe à aucun calcul.
  final String? titreCourse;

  /// Nom authentique du cheval, relu dans la composition conservée.
  /// `null` ou vide ⇒ « Nom indisponible » est affiché.
  final String? nomCheval;

  /// Situation de comparaison (§2.5), pour distinguer « aucune évolution » de
  /// « aucune donnée PMU ».
  final SituationComparaison? situation;

  /// Ouvre la fenêtre et charge l'explication depuis le service.
  ///
  /// [dateIso], [reunion] et [course] sont les TROIS composantes de l'identité
  /// authentique de la course, telles que l'écran les connaît déjà. Elles
  /// servent UNIQUEMENT à relire la composition nominative conservée
  /// (`observations` / `composition_course`). Si elles manquent, le nom ne peut
  /// pas être rapproché : la fenêtre affiche alors « Nom indisponible », jamais
  /// un nom deviné.
  ///
  /// ⚠️ Aucun état n'est modifié dans l'écran appelant (§18).
  static Future<void> ouvrir(
    BuildContext context,
    String cleIdentite,
    String numero, {
    ProjectionPronosticsService? service,
    String? titreCourse,
    String? dateIso,
    int? reunion,
    int? course,
    Map<String, String>? compositionFournie,
  }) async {
    //   Le dépôt de production est employé par défaut : aucun appelant n'a à
    //   connaître SQLite, et il n'existe qu'UN chemin de lecture.
    ProjectionPronosticsService? svc = service;
    if (svc == null) {
      final dynamic depot = PontElo.instance.depotPourSauvegarde;
      if (depot == null) return;
      svc = ProjectionPronosticsService(depot: depot);
    }

    // ── LE NOM, relu dans l'infrastructure nominative EXISTANTE ───────────
    //
    //   Aucune requête réseau, aucune écriture, aucun stockage parallèle :
    //   c'est la même lecture que le repli de production de
    //   `zone_turf_service.dart:3630`.
    String? nom;
    if (compositionFournie != null) {
      nom = compositionFournie[numero];
    } else if (dateIso != null && reunion != null && course != null) {
      try {
        final Map<String, String> composition =
            await CorpusPerformancesService.instance.chargerComposition(
          dateStr: dateIso,
          numR: reunion,
          numC: course,
        );
        nom = composition[numero];
      } catch (_) {
        //   Une composition illisible n'empêche jamais d'expliquer une aura :
        //   le nom est une présentation, pas une donnée de calcul.
        nom = null;
      }
    }

    final ExplicationCheval? e = await svc.expliquer(
      cleIdentite: cleIdentite,
      numero: numero,
    );
    if (!context.mounted) return;

    await showDialog<void>(
      context: context,
      //   La fenêtre est haute : on laisse le contenu décider de sa taille,
      //   le défilement prenant le relais au-delà.
      builder: (BuildContext ctx) => FenetreExplicationAura(
        explication: e,
        titreCourse: titreCourse,
        nomCheval: nom,
        cleIdentite: cleIdentite,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);

    return Dialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 40),
      child: ConstrainedBox(
        //   §18 : « une adaptation à la quantité d'informations disponible ».
        //   La fenêtre s'adapte, mais reste dans les limites de l'écran.
        constraints: const BoxConstraints(maxWidth: 520, maxHeight: 640),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            // ── EN-TÊTE : numéro + NOM + CROIX ROUGE EN HAUT À DROITE ────
            _Entete(
              titre: explication == null
                  ? 'Explication'
                  : composerTitreCheval(
                      numero: explication!.numero,
                      nom: nomCheval,
                    ),
              sousTitre: titreCourse,
              onFermer: () => Navigator.of(context).pop(),
            ),
            Divider(height: 1, color: theme.colorScheme.outlineVariant),

            // ── CORPS DÉFILANT VERTICALEMENT ─────────────────────────────
            Flexible(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(16, 14, 16, 20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    if (explication == null)
                      _AucuneTransition(situation: situation)
                    else
                      _Corps(
                        explication: explication!,
                        situation: situation,
                      ),

                    // ═══════════════════════════════════════════════════
                    //  ★ CHANTIER 56 / LOT 3 / É9 — BRIQUE 3 + §1.2
                    //
                    //  LA CONSULTATION DES ARCHIVES EST HORS DU
                    //  BRANCHEMENT, ET C'EST LA CORRECTION.
                    //
                    //  DÉFAUT MESURÉ, AVANT CETTE CORRECTION : la section
                    //  était placée DANS `_Corps`, qui n'est construit que
                    //  si `explication != null`. Or `explication` vaut
                    //  `null` dès qu'un cheval n'a AUCUNE transition
                    //  conservée — c'est-à-dire, très souvent, un cheval
                    //  sans aura. Conséquence : pour tous ces chevaux, la
                    //  consultation des deux pronostics historiques et de
                    //  la conservation était INACCESSIBLE.
                    //
                    //  La consultation des pronostics historiques ne doit
                    //  donc PAS dépendre de l'existence d'une aura. Elle
                    //  est désormais rendue ici, une seule fois, quel que
                    //  soit l'état de l'explication.
                    //
                    //  ⚠️ Lecture seule : aucune purge, aucune écriture.
                    //  ⚠️ Aucune transition n'est reconstruite.
                    // ═══════════════════════════════════════════════════
                    if (cleIdentite != null && cleIdentite!.isNotEmpty) ...<Widget>[
                      const SizedBox(height: 14),
                      Divider(
                          height: 1, color: theme.colorScheme.outlineVariant),
                      const SizedBox(height: 12),
                      Text(
                        'Conservation et archives',
                        style: theme.textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 8),
                      ConsultationConservation(
                        cleIdentite: cleIdentite!,
                        titreCourse: titreCourse,
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ═══════════════════════════════════════════════════════════════════════════
//  EN-TÊTE — la croix de fermeture est ROUGE et en HAUT À DROITE (§18)
// ═══════════════════════════════════════════════════════════════════════════

class _Entete extends StatelessWidget {
  const _Entete({
    required this.titre,
    required this.onFermer,
    this.sousTitre,
  });

  final String titre;
  final String? sousTitre;
  final VoidCallback onFermer;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 8, 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  titre,
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w800,
                  ),
                ),
                if (sousTitre != null && sousTitre!.trim().isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 2),
                    child: Text(
                      sousTitre!,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ),
              ],
            ),
          ),
          //   ★ CROIX ROUGE, EN HAUT À DROITE. Le libellé sémantique est
          //     explicite pour l'accessibilité.
          Semantics(
            button: true,
            label: 'Fermer',
            child: IconButton(
              onPressed: onFermer,
              iconSize: 26,
              color: const Color(0xFFD32F2F),
              icon: const Icon(Icons.close),
              tooltip: 'Fermer',
            ),
          ),
        ],
      ),
    );
  }
}

// ═══════════════════════════════════════════════════════════════════════════
//  CORPS
// ═══════════════════════════════════════════════════════════════════════════

class _AucuneTransition extends StatelessWidget {
  const _AucuneTransition({this.situation});

  final SituationComparaison? situation;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);

    //   §2.5 : ne pas confondre « l'analyse a eu lieu et n'a rien changé » avec
    //   « aucune donnée PMU n'est disponible ». Les deux messages diffèrent.
    final String message;
    switch (situation) {
      case SituationComparaison.analyseSansEvolution:
        message = 'L\'analyse PMU a été réalisée. Le classement du cheval est '
            'resté identique : aucune évolution n\'est à expliquer.';
      case SituationComparaison.sansDonneesPmu:
        message = 'Aucune donnée PMU n\'a été acquise pour cette course. On '
            'ignore ce qu\'une analyse aurait donné : ce n\'est ni une '
            'évolution, ni une absence d\'évolution démontrée.';
      case SituationComparaison.actualisationNonRealisee:
        message = 'Des données PMU existent, mais l\'actualisation du pronostic '
            'n\'a pas été réalisée. Aucune évolution n\'est donc conservée.';
      default:
        message = 'Aucune transition n\'est conservée pour ce cheval.';
    }

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Icon(Icons.info_outline, size: 18, color: theme.colorScheme.primary),
        const SizedBox(width: 8),
        Expanded(
          child: Text(message, style: theme.textTheme.bodyMedium),
        ),
      ],
    );
  }
}

class _Corps extends StatelessWidget {
  const _Corps({required this.explication, required this.situation});

  final ExplicationCheval explication;
  final SituationComparaison? situation;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final MotifAura? courant = explication.motifCourant;
    final Aura auraCourante = courant == MotifAura.ameliorationIndividuelleDemontree
        ? Aura.jaune
        : courant == MotifAura.degradationIndividuelleDemontree
            ? Aura.rouge
            : Aura.aucune;
    final CouleursAura c = CouleursAura.pour(auraCourante, theme.brightness);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        if (courant != null)
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: theme.colorScheme.surfaceContainerHighest,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(
                color: auraCourante == Aura.aucune
                    ? theme.colorScheme.outlineVariant
                    : c.coeur.withValues(alpha: 0.7),
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                if (auraCourante != Aura.aucune)
                  Row(
                    children: <Widget>[
                      PastilleNumeroAura(
                        numero: explication.numero,
                        aura: auraCourante,
                        taille: 28,
                      ),
                      const SizedBox(width: 8),
                      Text(
                        libelleAura(auraCourante),
                        style: theme.textTheme.titleSmall?.copyWith(
                          color: c.libelle,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ],
                  ),
                if (auraCourante != Aura.aucune) const SizedBox(height: 8),
                Text(
                  libelleMotifAura(courant),
                  style: theme.textTheme.bodyMedium,
                ),
              ],
            ),
          ),

        const SizedBox(height: 14),
        _Rangs(explication: explication),

        if (explication.aEvolutionsSuccessives) ...<Widget>[
          const SizedBox(height: 10),
          Text(
            '${explication.transitions.length} évolutions successives '
            'conservées — les plus anciennes ne sont jamais effacées.',
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ],

        const SizedBox(height: 16),
        Text(
          'Historique des changements',
          style: theme.textTheme.titleSmall?.copyWith(
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 8),
        for (int i = 0; i < explication.transitions.length; i++)
          _TransitionTile(
            index: i + 1,
            transition: explication.transitions[i],
            rangInitial: explication.rangInitial,
          ),

        const SizedBox(height: 14),
        Row(
          children: <Widget>[
            Icon(
              explication.verrouille ? Icons.lock_outline : Icons.schedule,
              size: 15,
              color: theme.colorScheme.onSurfaceVariant,
            ),
            const SizedBox(width: 6),
            Expanded(
              child: Text(
                explication.verrouille
                    ? 'Pronostic IA + PMU verrouillé à T−10 : ce classement est '
                        'définitif.'
                    : 'Pronostic IA + PMU non verrouillé : il peut encore '
                        'évoluer jusqu\'à T−10.',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ),
          ],
        ),

        const SizedBox(height: 10),
        //   §20 : la traçabilité est ANNONCÉE, pas seulement implicite.
        Text(
          'Source : états conservés dans c56_pronostic_initial et '
          'c56_actualisation. Aucune valeur n\'est recalculée ni reconstruite.',
          style: theme.textTheme.bodySmall?.copyWith(
            fontSize: 10,
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
      ],
    );
  }
}

/// Les deux rangs RÉELS parmi tous les partants (§19).
class _Rangs extends StatelessWidget {
  const _Rangs({required this.explication});

  final ExplicationCheval explication;

  @override
  Widget build(BuildContext context) {
    final int? initial = explication.rangInitial;
    final int? finalRang = explication.rangFinal;
    final int? progression = explication.progressionTotale;

    return Row(
      children: <Widget>[
        Expanded(
          child: _Valeur(
            label: 'Rang IA initial',
            valeur: initial == null ? '—' : '$initial',
            note: 'parmi tous les partants',
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: _Valeur(
            label: 'Rang IA + PMU',
            valeur: finalRang == null ? '—' : '$finalRang',
            note: 'parmi tous les partants',
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: _Valeur(
            label: 'Variation',
            valeur: progression == null
                ? '—'
                : progression == 0
                    ? '0'
                    : '${progression > 0 ? '+' : ''}$progression',
            //   Un rang plus PETIT est MEILLEUR : une progression positive
            //   signifie donc des positions GAGNÉES.
            note: progression == null
                ? 'indéterminable'
                : progression > 0
                    ? 'positions gagnées'
                    : progression < 0
                        ? 'positions perdues'
                        : 'inchangé',
          ),
        ),
      ],
    );
  }
}

class _Valeur extends StatelessWidget {
  const _Valeur({
    required this.label,
    required this.valeur,
    required this.note,
  });

  final String label;
  final String valeur;
  final String note;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 8),
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text(label, style: theme.textTheme.labelSmall),
          const SizedBox(height: 2),
          Text(
            valeur,
            style: theme.textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.w800,
            ),
          ),
          Text(
            note,
            style: theme.textTheme.labelSmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
              fontSize: 9,
            ),
          ),
        ],
      ),
    );
  }
}

/// Une transition : heure RÉELLE, rang, scores, et justification démontrée.
class _TransitionTile extends StatelessWidget {
  const _TransitionTile({
    required this.index,
    required this.transition,
    required this.rangInitial,
  });

  final int index;
  final TransitionAffichee transition;
  final int? rangInitial;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final Aura aura = transition.motif == MotifAura.ameliorationIndividuelleDemontree
        ? Aura.jaune
        : transition.motif == MotifAura.degradationIndividuelleDemontree
            ? Aura.rouge
            : Aura.aucune;
    final CouleursAura c = CouleursAura.pour(aura, theme.brightness);

    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(8),
        border: Border.all(
          color: aura == Aura.aucune
              ? theme.colorScheme.outlineVariant
              : c.coeur.withValues(alpha: 0.6),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              Text(
                '#$index',
                style: theme.textTheme.labelMedium?.copyWith(
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(width: 8),
              //   §19 : « Les dates et heures RÉELLES des changements. »
              //   Un instant illisible est DIT illisible, jamais remplacé par
              //   l'heure courante.
              Text(
                transition.instant == null
                    ? 'heure non conservée'
                    : _formaterInstant(transition.instant!),
                style: theme.textTheme.labelMedium,
              ),
              const Spacer(),
              if (rangInitial != null && transition.rang != null)
                Text(
                  '$rangInitial → ${transition.rang}',
                  style: theme.textTheme.labelMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
            ],
          ),
          const SizedBox(height: 6),
          Wrap(
            spacing: 14,
            runSpacing: 4,
            children: <Widget>[
              _Paire(
                label: 'Score brut T₀',
                valeur: _formaterNombre(transition.scoreBrutT0),
              ),
              _Paire(
                label: 'Score brut à l\'instant',
                valeur: _formaterNombre(transition.scoreBrutT),
              ),
              _Paire(
                label: 'Ajustement propre',
                //   ★ C'est LA valeur qui démontre la causalité : le
                //     contrefactuel §14, C_i(t) − C_i(t₀).
                valeur: _formaterNombre(transition.differentielPropre),
                accent: aura != Aura.aucune ? c.libelle : null,
              ),
              _Paire(
                label: 'Score normalisé',
                valeur: _formaterNombre(transition.scoreNormalise),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            libelleMotifAura(transition.motif),
            style: theme.textTheme.bodySmall,
          ),
        ],
      ),
    );
  }
}

class _Paire extends StatelessWidget {
  const _Paire({required this.label, required this.valeur, this.accent});

  final String label;
  final String valeur;
  final Color? accent;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    return RichText(
      text: TextSpan(
        style: theme.textTheme.bodySmall,
        children: <TextSpan>[
          TextSpan(
            text: '$label : ',
            style: TextStyle(color: theme.colorScheme.onSurfaceVariant),
          ),
          TextSpan(
            text: valeur,
            style: TextStyle(
              fontWeight: FontWeight.w700,
              color: accent ?? theme.colorScheme.onSurface,
            ),
          ),
        ],
      ),
    );
  }
}

// ═══════════════════════════════════════════════════════════════════════════
//  MISE EN FORME
// ═══════════════════════════════════════════════════════════════════════════

String _formaterInstant(DateTime d) {
  final DateTime l = d.toLocal();
  final String jj = l.day.toString().padLeft(2, '0');
  final String mm = l.month.toString().padLeft(2, '0');
  final String hh = l.hour.toString().padLeft(2, '0');
  final String mi = l.minute.toString().padLeft(2, '0');
  final String ss = l.second.toString().padLeft(2, '0');
  return '$jj/$mm/${l.year} à $hh:$mi:$ss';
}

/// Un nombre non conservé est affiché « — », jamais « 0 » : un zéro inventé
/// se lirait comme un ajustement nul mesuré.
String _formaterNombre(double? v) {
  if (v == null) return '—';
  return v.toStringAsFixed(4);
}

// ═══════════════════════════════════════════════════════════════════════════
//  §8 — LA FENÊTRE DE NOTION « Victoire » / « Placement »
//
//  ── POURQUOI ELLE EST ICI, DANS CE FICHIER ────────────────────────────────
//
//  La consigne est littérale : « Réutiliser le système de fenêtre dynamique
//  actuellement employé pour les numéros de chevaux de la ligne IA + PMU. Ne
//  pas créer un deuxième système de fenêtres concurrent. »
//
//  Elle est donc construite sur le MÊME `Dialog`, le MÊME `_Entete` (croix
//  ROUGE en haut à droite), les MÊMES `insetPadding`, `maxWidth: 520`,
//  `maxHeight: 640`, le MÊME défilement vertical et la MÊME fermeture
//  (`Navigator.of(context).pop()`). Il n'existe qu'UN système de fenêtres.
//
//  ── CE QU'ELLE MONTRE, ET RIEN DE PLUS ──────────────────────────────────
//
//  Deux notions seulement, avec leur définition EXACTE (littéraux de la
//  consigne) :
//
//    Victoire  → « Probabilité que le cheval termine premier. »
//    Placement → « Probabilité que le cheval termine dans les places
//                 rémunérées. »
//
//  Le NOMBRE de places rémunérées est celui de la COURSE (règle de
//  l'opérateur : 3 places à partir de 8 partants, 2 en dessous), et il est
//  affiché pour que « les places rémunérées » ne reste pas une abstraction.
//
//  ⚠️ Elle ne calcule RIEN, ne lit aucun dépôt, ne modifie aucun état.
// ═══════════════════════════════════════════════════════════════════════════

/// Les deux notions explicables du panneau Détails IA (§8).
enum NotionProbabilite { victoire, placement }

/// Le libellé EXACT du titre de la fenêtre.
String titreNotionProbabilite(NotionProbabilite notion) {
  switch (notion) {
    case NotionProbabilite.victoire:
      return 'Victoire';
    case NotionProbabilite.placement:
      return 'Placement';
  }
}

/// La définition EXACTE, littérale de la consigne (§8).
///
/// ⚠️ Ce sont les deux seules phrases autorisées. Aucun écran ne doit en
///    proposer une variante : elles sont écrites UNE SEULE FOIS, ici.
String definitionNotionProbabilite(NotionProbabilite notion) {
  switch (notion) {
    case NotionProbabilite.victoire:
      return 'Probabilité que le cheval termine premier.';
    case NotionProbabilite.placement:
      return 'Probabilité que le cheval termine dans les places rémunérées.';
  }
}

/// Complément factuel : le nombre de places rémunérées de CETTE course.
///
/// `null` ⇒ la course n'a pas de nombre d'inscrits exploitable : on n'écrit
/// alors aucune précision chiffrée plutôt que d'en inventer une.
String? precisionPlacesRemunerees(int? places) {
  if (places == null || places < 2) return null;
  return 'Pour cette course, $places places sont rémunérées.';
}

/// La fenêtre d'explication d'une NOTION du panneau Détails IA.
///
/// Elle vit dans le fichier de [FenetreExplicationAura] pour qu'il n'existe
/// qu'UN système de fenêtres dans le dossier `widgets/ia/`.
class FenetreNotionProbabilite extends StatelessWidget {
  const FenetreNotionProbabilite({
    super.key,
    required this.notion,
    this.titreCheval,
    this.placesRemunerees,
  });

  final NotionProbabilite notion;

  /// `Cheval n° 7 — NOM`, ou `null` si la notion est expliquée sans cheval.
  final String? titreCheval;

  /// Nombre de places rémunérées de la course, quand il est connu.
  final int? placesRemunerees;

  /// Ouvre la fenêtre de notion, avec le MÊME mécanisme que [ouvrir].
  static Future<void> ouvrir(
    BuildContext context, {
    required NotionProbabilite notion,
    String? titreCheval,
    int? placesRemunerees,
  }) {
    return showDialog<void>(
      context: context,
      builder: (BuildContext ctx) => FenetreNotionProbabilite(
        notion: notion,
        titreCheval: titreCheval,
        placesRemunerees: placesRemunerees,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final String? precision = notion == NotionProbabilite.placement
        ? precisionPlacesRemunerees(placesRemunerees)
        : null;

    return Dialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 40),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 520, maxHeight: 640),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            _Entete(
              titre: titreNotionProbabilite(notion),
              sousTitre: titreCheval,
              onFermer: () => Navigator.of(context).pop(),
            ),
            Divider(height: 1, color: theme.colorScheme.outlineVariant),
            Flexible(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(16, 14, 16, 20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      definitionNotionProbabilite(notion),
                      style: theme.textTheme.bodyMedium?.copyWith(
                        height: 1.45,
                      ),
                    ),
                    if (precision != null) ...<Widget>[
                      const SizedBox(height: 10),
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: <Widget>[
                          Icon(Icons.info_outline,
                              size: 16, color: theme.colorScheme.primary),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              precision,
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: theme.colorScheme.onSurfaceVariant,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
