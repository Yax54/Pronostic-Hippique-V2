// ═══════════════════════════════════════════════════════════════════════════
//  CHANTIER 56 / LOT 3 / É8 — BLOC « DEUX PRONOSTICS » POUR LA FICHE COURSE
// ═══════════════════════════════════════════════════════════════════════════
///
///  C'est le RACCORDEMENT RÉEL exigé par §3 : « Ne pas livrer uniquement des
///  composants isolés qui ne sont utilisés nulle part dans l'application. »
///
///  Ce bloc est monté dans `CourseDetailScreen._buildTabIA()`, entre la carte
///  « Sélection IA » historique et le classement complet. Il consomme :
///   • [PontDoublePronostic] pour résoudre l'identité et charger la projection ;
///   • [DoublePronosticView] pour l'affichage des deux lignes et des auras ;
///   • [FenetreExplicationAura] pour les explications détaillées.
///
///  ⚠️ AUCUN état n'est modifié dans l'écran hôte : ce bloc ne touche ni aux
///     paris, ni à la navigation, ni au pronostic historique `_pronostic`.
///     §18 : consulter une aura ne déclenche aucune modification de pari.
///
///  ⚠️ Le widget historique `_buildTop5Card()` (qui affiche `_pronostic.top5`)
///     reste INCHANGÉ : il porte le pronostic IA calculé à la volée par
///     `IaPronosticEngine.genererPronostic`. Les deux lignes d'É8 sont une
///     vue ADDITIONNELLE, adossée aux états conservés `c56_*`. Aucune
///     suppression, aucune substitution : §31 exige de préserver toutes les
///     fonctionnalités existantes.
// ═══════════════════════════════════════════════════════════════════════════
library;

import 'package:flutter/material.dart';

import '../../models/zt_models.dart';
import '../../services/decision_persistee_course.dart' show deciderOuLire;
import '../../services/projection_pronostics_pmu.dart';
import 'double_pronostic_view.dart';
import 'fenetre_explication_aura.dart';
import 'ligne_reussite_pari_ia.dart';
import 'pont_double_pronostic.dart';

class BlocDoublePronostic extends StatefulWidget {
  const BlocDoublePronostic({
    super.key,
    required this.course,
    required this.reunion,
    this.nombreAffiche = 5,
    this.service,
  });

  final ZtCourse course;
  final ZtReunion reunion;

  /// Nombre de chevaux attendu par CET écran (§7). La fiche course affiche
  /// le TOP5 : 5. Ce paramètre n'est pas une règle métier nouvelle, il
  /// applique celle de l'écran.
  final int nombreAffiche;

  /// Service injectable pour les tests. `null` ⇒ dépôt de production.
  final ProjectionPronosticsService? service;

  @override
  State<BlocDoublePronostic> createState() => _BlocDoublePronosticState();
}

class _BlocDoublePronosticState extends State<BlocDoublePronostic> {
  EtatProjection _etat = const EtatProjection.initial();

  /// ★ É9 — NUMÉRO DE LA DEMANDE EN COURS.
  ///
  /// ⚠️ DÉFAUT MESURÉ, ET POURQUOI CE COMPTEUR EST NÉCESSAIRE : `_charger()`
  ///    est asynchrone. Si l'utilisateur change de course (ou appuie sur
  ///    « Recharger ») pendant qu'une lecture SQLite est en vol, la réponse
  ///    ANCIENNE revient APRÈS la nouvelle et écrasait l'état affiché : le
  ///    widget montrait alors la projection d'une AUTRE course, ou un état
  ///    périmé. Une garde `mounted` ne suffit pas — elle autorise précisément
  ///    ce cas, puisque le widget est bien monté.
  ///
  ///    Chaque chargement reçoit un numéro ; seul le dernier a le droit
  ///    d'écrire l'état. Un résultat dont le numéro n'est plus courant est
  ///    ABANDONNÉ, jamais affiché.
  int _generationDemande = 0;

  /// ★ Le type de pari du ticket affiché, résolu UNE fois par course depuis la
  ///   DÉCISION COMMUNE (`deciderOuLire`), jamais dans `build` (§18).
  String _typePari = '';

  void _actualisation() {
    if (mounted && const PontDoublePronostic().actualisationConcerne(
      course: widget.course, reunion: widget.reunion,
    )) {
      _charger();
    }
  }

  @override
  void dispose() {
    const PontDoublePronostic().actualisations.removeListener(_actualisation);
    // Invalide toute réponse encore en vol : après `dispose()`, plus aucune
    // génération n'est courante, donc aucun `setState` ne sera tenté.
    _generationDemande++;
    super.dispose();
  }

  @override
  void initState() {
    super.initState();
    const PontDoublePronostic().actualisations.addListener(_actualisation);
    _charger();
  }

  @override
  void didUpdateWidget(covariant BlocDoublePronostic old) {
    super.didUpdateWidget(old);
    //   Un changement de course doit recharger : sans cela, l'écran
    //   afficherait la projection de la course précédente.
    if (old.course != widget.course ||
        old.reunion != widget.reunion ||
        old.nombreAffiche != widget.nombreAffiche) {
      _charger();
    }
  }

  Future<void> _charger() async {
    final int generation = ++_generationDemande;
    if (mounted) {
      setState(() => _etat = const EtatProjection(
            etat: EtatChargementProjection.chargement,
          ));
    }
    final EtatProjection e = await const PontDoublePronostic().charger(
      course: widget.course,
      reunion: widget.reunion,
      nombreAffiche: widget.nombreAffiche,
      service: widget.service,
    );
    // ★ Seule la demande la plus récente écrit l'état. Une réponse tardive
    //   d'une course précédente est ignorée, jamais affichée.
    if (!mounted || generation != _generationDemande) return;
    setState(() {
      _etat = e;
      _typePari = _resoudreTypePari();
    });
  }

  /// Le type de pari du ticket affiché, lu sur la décision commune.
  ///
  /// ⚠️ `deciderOuLire` est le point d'entrée décisionnel UNIQUE du BLOC 1 :
  ///    le type ne peut donc pas être un littéral local, ni un plafond
  ///    d'affichage. Une abstention rend son libellé tel quel, et le composant
  ///    publiera « Non disponible » avec son motif.
  String _resoudreTypePari() =>
      deciderOuLire(course: widget.course).recommandation.typePari;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color:
            theme.colorScheme.surfaceContainerHighest.withValues(alpha: 0.45),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: theme.colorScheme.outlineVariant),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              Icon(Icons.compare_arrows,
                  size: 18, color: theme.colorScheme.primary),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  'Pronostic IA et pronostic IA + PMU',
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              IconButton(
                onPressed: _etat.etat == EtatChargementProjection.chargement
                    ? null
                    : _charger,
                icon: const Icon(Icons.refresh, size: 18),
                tooltip: 'Recharger',
                visualDensity: VisualDensity.compact,
              ),
            ],
          ),
          const SizedBox(height: 4),
          _corps(context),
        ],
      ),
    );
  }

  Widget _corps(BuildContext context) {
    final ThemeData theme = Theme.of(context);

    switch (_etat.etat) {
      case EtatChargementProjection.initial:
      case EtatChargementProjection.chargement:
        return const Padding(
          padding: EdgeInsets.symmetric(vertical: 18),
          child: Center(
            child: SizedBox(
              width: 20,
              height: 20,
              child: CircularProgressIndicator(strokeWidth: 2),
            ),
          ),
        );

      case EtatChargementProjection.disponible:
        final ProjectionPronostics? p = _etat.projection;
        final String? cle = _etat.cleIdentite;
        if (p == null || cle == null) {
          return _message(context, 'Projection indisponible.');
        }
        return DoublePronosticView(
          projection: p,
          cleIdentite: cle,
          //   ★ §4 : « Réussite du pari » + « Détails IA ⌄ » SOUS la ligne 1,
          //     et un seul panneau pour tout le ticket (§9). Le composant est
          //     COMMUN : mêmes libellés, mêmes couleurs, mêmes valeurs que
          //     partout ailleurs dans l'application.
          sousLigneInitiale: LigneReussitePariIaDepuisCourse(
            course: widget.course,
            typePari: _typePari,
            couleurTexte: theme.colorScheme.onSurface,
          ),
          onExpliquer: (BuildContext ctx, String numero) =>
              FenetreExplicationAura.ouvrir(
            ctx,
            cle,
            numero,
            service: widget.service,
            titreCourse: _titreCourse(),
            // ★ É8 — les TROIS composantes de l'identité authentique de la
            //   course, résolues par la fabrique de production
            //   `resoudreIdentiteT0()`. Elles servent uniquement à relire la
            //   composition nominative conservée (`observations`).
            dateIso: _etat.dateIso,
            reunion: _etat.reunion,
            course: _etat.course,
          ),
        );

      //   ⚠️ Ne jamais présenter un état technique comme un défaut de
      //      l'application : une seule référence pour la chaîne T₀ n'existe
      //      qu'à partir du moment où la course a été capturée. C'est un état
      //      NORMAL avant la capture, pas une panne.
      case EtatChargementProjection.identiteIndisponible:
        return _message(
          context,
          'Référence T₀ indisponible pour cette course : son identité ne peut '
                  'pas être établie. Aucune comparaison n\'est donc possible. '
                  '${_etat.message ?? ''}'
              .trim(),
        );

      case EtatChargementProjection.depotIndisponible:
        return _message(
          context,
          'Aucune référence T₀ n\'est encore conservée sur cet appareil : la '
          'comparaison IA / IA + PMU sera disponible dès la première capture.',
        );

      case EtatChargementProjection.erreur:
        return _message(
          context,
          _etat.message ?? 'Lecture impossible.',
          couleur: theme.colorScheme.error,
        );
    }
  }

  Widget _message(BuildContext context, String texte, {Color? couleur}) {
    final ThemeData theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Icon(Icons.info_outline,
              size: 16, color: couleur ?? theme.colorScheme.onSurfaceVariant),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              texte,
              style: theme.textTheme.bodySmall?.copyWith(
                color: couleur ?? theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ),
        ],
      ),
    );
  }

  String _titreCourse() {
    final String date = widget.reunion.dateStr;
    final String jj = date.length == 8 ? date.substring(0, 2) : '';
    final String mm = date.length == 8 ? date.substring(2, 4) : '';
    final String aaaa = date.length == 8 ? date.substring(4, 8) : '';
    final String jour = aaaa.isEmpty ? date : '$jj/$mm/$aaaa';
    return '${widget.reunion.code} C${widget.course.numCourse}'
        '${jour.isEmpty ? '' : ' — $jour'}';
  }
}
