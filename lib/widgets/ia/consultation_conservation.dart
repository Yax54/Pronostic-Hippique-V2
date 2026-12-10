// ═══════════════════════════════════════════════════════════════════════════
//  CHANTIER 56 / LOT 3 / É9 — BRIQUE 3 : HISTORIQUES ET ARCHIVES
// ═══════════════════════════════════════════════════════════════════════════
///
///  RÔLE
///  ────
///  Donner à l'utilisateur un point de CONSULTATION des deux pronostics
///  historiques et de leurs transitions, adossé au service de conservation
///  réellement écrit en É7 — [ConservationComparativeT0].
///
///  ── POURQUOI CE WIDGET EXISTE ─────────────────────────────────────────────
///
///  `[MESURÉ]` : avant ce fichier, `ConservationComparativeT0` n'avait **aucun
///  consommateur applicatif**. Le service savait qualifier la conservation d'une
///  course et restituer ses transitions, mais aucun écran ne le sollicitait :
///  la connaissance était produite et jamais montrée.
///
///  ⚠️ CE WIDGET NE PURGE RIEN. Il n'appelle aucune suppression, aucun
///     `DELETE`, aucun nettoyage différé. `qualifierConservation` est une
///     lecture : elle évalue des règles et publie un verdict. C'est
///     exactement l'usage prévu par É7 (`kPurgeE1CActivee = false` reste
///     inchangé, et le service ne supprime lui-même jamais rien).
///
///  ⚠️ CE WIDGET N'ÉCRIT RIEN. Aucune table, aucune ligne, aucun fichier.
///
///  ⚠️ CE WIDGET N'INVENTE RIEN. Une donnée absente reste absente : la
///     référence T₀ manquante est annoncée « manquante », un état illisible est
///     annoncé « ALTÉRÉ », et aucune transition n'est reconstruite.
// ═══════════════════════════════════════════════════════════════════════════
library;

import 'package:flutter/material.dart';

import '../../data/connaissances/_adapters/pont_elo.dart';
import '../../services/conservation_comparative_t0.dart';

/// Consultation, en lecture seule, de la conservation et des transitions.
class ConsultationConservation extends StatefulWidget {
  const ConsultationConservation({
    super.key,
    required this.cleIdentite,
    this.titreCourse,
    this.service,
  });

  /// Clé d'identité authentique de la course (`ci_<16>`).
  final String cleIdentite;

  /// Identité lisible de la course, purement descriptive.
  final String? titreCourse;

  /// Service injectable pour les tests. `null` ⇒ dépôt de production.
  final ConservationComparativeT0? service;

  @override
  State<ConsultationConservation> createState() =>
      _ConsultationConservationState();
}

class _ConsultationConservationState extends State<ConsultationConservation> {
  bool _chargement = true;

  /// `null` tant que la qualification n'a pas abouti, ou si elle a échoué.
  ConservationCourse? _conservation;

  List<TransitionCheval> _transitions = <TransitionCheval>[];

  /// Message d'échec, publié tel quel. Jamais un silence.
  String? _erreur;

  @override
  void initState() {
    super.initState();
    _charger();
  }

  @override
  void didUpdateWidget(covariant ConsultationConservation old) {
    super.didUpdateWidget(old);
    if (old.cleIdentite != widget.cleIdentite) {
      _charger();
    }
  }

  Future<void> _charger() async {
    if (mounted) {
      setState(() {
        _chargement = true;
        _erreur = null;
      });
    }

    ConservationComparativeT0? svc = widget.service;
    if (svc == null) {
      final dynamic depot = PontElo.instance.depotPourSauvegarde;
      if (depot == null) {
        if (!mounted) return;
        setState(() {
          _chargement = false;
          _erreur = 'Les archives ne sont pas encore accessibles.';
        });
        return;
      }
      svc = ConservationComparativeT0(depot: depot);
    }

    try {
      final ConservationCourse c =
          await svc.qualifierConservation(widget.cleIdentite);
      final List<TransitionCheval> t = await svc.transitions(widget.cleIdentite);
      if (!mounted) return;
      setState(() {
        _conservation = c;
        _transitions = t;
        _chargement = false;
      });
    } catch (e) {
      //   Une lecture impossible est PUBLIÉE. On ne fabrique ni verdict ni
      //   transition pour remplir l'écran.
      if (!mounted) return;
      setState(() {
        _chargement = false;
        _erreur = 'Consultation des archives impossible : $e';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);

    if (_chargement) {
      return Row(
        children: <Widget>[
          Icon(Icons.hourglass_empty,
              size: 13, color: theme.colorScheme.onSurfaceVariant),
          const SizedBox(width: 5),
          Expanded(
            child: Text(
              'Lecture des archives…',
              style: theme.textTheme.bodySmall?.copyWith(
                fontSize: 11,
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ),
        ],
      );
    }

    if (_erreur != null) {
      return Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Icon(Icons.info_outline, size: 13, color: theme.colorScheme.error),
          const SizedBox(width: 5),
          Expanded(
            child: Text(
              _erreur!,
              style: theme.textTheme.bodySmall?.copyWith(
                fontSize: 11,
                color: theme.colorScheme.error,
              ),
            ),
          ),
        ],
      );
    }

    final ConservationCourse? c = _conservation;
    if (c == null) {
      return Text(
        'Aucune archive n\'est conservée pour cette course.',
        style: theme.textTheme.bodySmall?.copyWith(
          fontSize: 11,
          color: theme.colorScheme.onSurfaceVariant,
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        _ligne(theme, 'Conservation', _libelleConservation(c),
            couleur: c.conserver
                ? theme.colorScheme.onSurface
                : theme.colorScheme.error),
        _ligne(theme, 'Motif', c.raison),
        _ligne(theme, 'Référence T₀', _libelleReference(c.reference),
            couleur: c.reference == EtatReferenceInitiale.nonIntegre
                ? theme.colorScheme.error
                : null),
        _ligne(theme, 'Situation', _libelleSituation(c.situation)),
        _ligne(theme, 'Verrou T−10', _libelleVerrouillage(c.verrouillage)),
        _ligne(theme, 'Résultat officiel',
            c.resultatOfficielPresent ? 'rattaché' : 'non rattaché'),
        _ligne(theme, 'Transitions conservées', '${_transitions.length}'),
        if (_transitions.isNotEmpty) ...<Widget>[
          const SizedBox(height: 6),
          _HistoriqueTransitions(transitions: _transitions),
        ],
      ],
    );
  }

  Widget _ligne(ThemeData theme, String intitule, String valeur,
      {Color? couleur}) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 3),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          SizedBox(
            width: 132,
            child: Text(
              intitule,
              style: theme.textTheme.bodySmall?.copyWith(
                fontSize: 11,
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ),
          Expanded(
            child: Text(
              valeur,
              style: theme.textTheme.bodySmall?.copyWith(
                fontSize: 11,
                color: couleur ?? theme.colorScheme.onSurface,
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// Le verdict, dit en clair — jamais un code interne.
  static String _libelleConservation(ConservationCourse c) {
    if (c.conserver) {
      return c.illimitee
          ? 'conservé, sans limite de durée'
          : 'conservé ${c.joursConservation} jours';
    }
    //   ⚠️ « supprimable selon règle » n'est PAS une suppression : aucune
    //      donnée n'a été effacée, et ce service n'efface jamais rien.
    return 'aucune suppression exécutée — les archives sont intactes';
  }

  static String _libelleReference(EtatReferenceInitiale r) {
    switch (r) {
      case EtatReferenceInitiale.disponible:
        return 'capturée et intègre';
      case EtatReferenceInitiale.manquante:
        return 'manquante (aucune reconstruction)';
      case EtatReferenceInitiale.nonIntegre:
        return 'ALTÉRÉE — non utilisable';
    }
  }

  static String _libelleSituation(SituationComparaison? s) {
    if (s == null) return 'indéterminée';
    switch (s) {
      case SituationComparaison.analyseAvecEvolution:
        return 'analyse PMU réalisée, classement modifié';
      case SituationComparaison.analyseSansEvolution:
        return 'analyse PMU réalisée, classement inchangé';
      case SituationComparaison.sansDonneesPmu:
        return 'aucune donnée PMU acquise';
      case SituationComparaison.actualisationNonRealisee:
        return 'actualisation PMU non réalisée';
      case SituationComparaison.verrouillageNormal:
        return 'verrouillage T−10';
      case SituationComparaison.courseAnnulee:
        return 'course annulée';
    }
  }

  /// ★ ARB-53 — QUATRE qualifications distinctes, et non trois.
  ///
  /// ⚠️ « Retardée » et « manquée » ne sont PLUS fusionnées : la première
  ///    signifie qu'un verrou EXISTE (posé après l'échéance), la seconde qu'il
  ///    n'existe PAS et que l'échéance est passée. Les confondre présentait une
  ///    attente normale comme un manquement, ou l'inverse.
  static String _libelleVerrouillage(VerdictVerrouillage v) {
    switch (v) {
      case VerdictVerrouillage.poseNormale:
        return 'posé dans les délais';
      case VerdictVerrouillage.poseRetardee:
        return 'posé en retard';
      case VerdictVerrouillage.manquee:
        return 'manqué — échéance T−10 révolue sans verrou';
      case VerdictVerrouillage.indeterminate:
        return 'indéterminé';
    }
  }
}

/// L'historique des transitions, replié par défaut.
class _HistoriqueTransitions extends StatefulWidget {
  const _HistoriqueTransitions({required this.transitions});

  final List<TransitionCheval> transitions;

  @override
  State<_HistoriqueTransitions> createState() => _HistoriqueTransitionsState();
}

class _HistoriqueTransitionsState extends State<_HistoriqueTransitions> {
  bool _ouvert = false;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        GestureDetector(
          onTap: () => setState(() => _ouvert = !_ouvert),
          behavior: HitTestBehavior.opaque,
          child: Row(
            children: <Widget>[
              Icon(_ouvert ? Icons.expand_less : Icons.expand_more,
                  size: 14, color: theme.colorScheme.primary),
              const SizedBox(width: 3),
              Text(
                _ouvert
                    ? 'Masquer l\'historique des transitions'
                    : 'Voir l\'historique des transitions',
                style: theme.textTheme.bodySmall?.copyWith(
                  fontSize: 11,
                  color: theme.colorScheme.primary,
                ),
              ),
            ],
          ),
        ),
        if (_ouvert) ...<Widget>[
          const SizedBox(height: 4),
          for (final TransitionCheval t in widget.transitions)
            Padding(
              padding: const EdgeInsets.only(bottom: 2),
              child: Text(
                _resumer(t),
                style: theme.textTheme.bodySmall?.copyWith(
                  fontSize: 10,
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ),
        ],
      ],
    );
  }

  /// Un résumé FACTUEL d'une transition : numéro, rang avant → après, cause.
  ///
  /// Aucune interprétation n'est ajoutée : la cause vient du service.
  static String _resumer(TransitionCheval t) {
    final String rangs = '${t.rangA} → ${t.rangB}';
    return 'N°${t.numero} : rang $rangs (${_libelleCause(t.cause)})';
  }

  static String _libelleCause(CauseTransition c) {
    switch (c) {
      case CauseTransition.variationIndividuelle:
        return 'score et rang ont bougé';
      case CauseTransition.deplacementMecanique:
        return 'déplacement mécanique';
      case CauseTransition.scoreSansEffetSurRang:
        return 'score modifié, rang inchangé';
      case CauseTransition.nonDeterminee:
        return 'cause non déterminée';
    }
  }
}
