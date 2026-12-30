// ═══════════════════════════════════════════════════════════════════════════
//  CHANTIER 56 / LOT 3 / É9 — LES DEUX PRONOSTICS, FORMAT COMPACT
// ═══════════════════════════════════════════════════════════════════════════
///
///  RÔLE
///  ────
///  Afficher les DEUX pronostics — IA initiale et IA + PMU — dans un espace
///  contraint : carte d'accueil, ligne de liste de courses, tuile de programme,
///  carte de « Best Bet ». C'est le pendant de [BlocDoublePronostic], qui
///  occupe, lui, toute la largeur d'un onglet de fiche course.
///
///  ── POURQUOI UN COMPOSANT SÉPARÉ, ET NON UN PARAMÈTRE DE PLUS ────────────
///
///  [BlocDoublePronostic] affiche les deux lignes en pleine largeur, avec
///  l'état temporel développé et les avertissements en clair. Ce rendu est
///  illisible dans une rangée de 60 pixels de haut. Le format compact doit donc
///  condenser sans rien perdre de ce qui porte du sens :
///    • les DEUX lignes restent distinctes et nommées ;
///    • la ligne 2 porte SEULE les auras (§17) ;
///    • le verrouillage T−10 est ANNONCÉ, pas sous-entendu ;
///    • les noms authentiques sont conservés ;
///    • un appui ouvre la fenêtre explicative complète.
///
///  ⚠️ Ce composant ne calcule RIEN. Il reçoit une projection déjà construite
///     par la source commune validée en brique 1, et il la rend. Aucun score,
///     aucun rang, aucune aura n'est recalculé ici (§26).
///
///  ⚠️ Il ne touche NI aux paris, NI aux mises, NI aux gains, NI aux
///     notifications : c'est un affichage.
// ═══════════════════════════════════════════════════════════════════════════
library;

import 'package:flutter/material.dart';

import '../../models/zt_models.dart';
import '../../services/conservation_comparative_t0.dart'
    show EtatReferenceInitiale;
import '../../services/decision_persistee_course.dart'
    show DecisionCourse, deciderOuLire;
import '../../services/projection_pronostics_pmu.dart';
import 'aura_cheval.dart';
import 'fenetre_explication_aura.dart';
import 'ligne_reussite_pari_ia.dart';
import 'pont_double_pronostic.dart';

/// Les deux pronostics, en une seule rangée compacte.
///
/// [nombreAffiche] est la règle de l'écran hôte : la pastille de la ligne 1 et
/// celle de la ligne 2 en montrent [nombreAffiche] chevaux, jamais un nombre
/// imposé par ce composant.
class LigneDoubleCompacte extends StatefulWidget {
  const LigneDoubleCompacte({
    super.key,
    required this.course,
    required this.reunion,
    this.nombreAffiche = 3,
    this.taillePastille = 26,
    this.afficherNoms = true,
    this.service,
  });

  final ZtCourse course;
  final ZtReunion? reunion;

  /// Nombre de chevaux affiché par ligne, selon la règle de l'écran hôte.
  final int nombreAffiche;

  final double taillePastille;

  /// Afficher les noms authentiques des chevaux. `false` pour les contextes
  /// où seule la pastille du numéro tient (tuile de programme).
  final bool afficherNoms;

  /// Service injectable pour les tests. `null` ⇒ dépôt de production.
  final ProjectionPronosticsService? service;

  @override
  State<LigneDoubleCompacte> createState() => _LigneDoubleCompacteState();
}

class _LigneDoubleCompacteState extends State<LigneDoubleCompacte> {
  EtatProjection _etat = const EtatProjection.initial();

  /// ★ Numéro de la demande courante. Seule la plus récente peut écrire
  ///   l'état : une réponse tardive d'une AUTRE course est abandonnée.
  ///   Même mécanisme que [BlocDoublePronostic], pour la même raison mesurée.
  int _generationDemande = 0;

  /// ★ Le type de pari du ticket affiché, résolu UNE fois par (course,
  ///   réunion) et non à chaque `build` (§18 : le panneau fermé ne doit pas
  ///   provoquer de recalcul). `null` ⇒ pas encore résolu.
  String? _typePari;

  @override
  void initState() {
    super.initState();
    const PontDoublePronostic().actualisations.addListener(_actualisation);
    _charger();
  }

  @override
  void didUpdateWidget(covariant LigneDoubleCompacte old) {
    super.didUpdateWidget(old);
    if (old.course != widget.course ||
        old.reunion != widget.reunion ||
        old.nombreAffiche != widget.nombreAffiche) {
      _charger();
    }
  }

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
    _generationDemande++;
    super.dispose();
  }

  Future<void> _charger() async {
    final int generation = ++_generationDemande;
    if (mounted) {
      setState(() => _etat =
          const EtatProjection(etat: EtatChargementProjection.chargement));
    }
    //   ★ Le type de pari vient de la DÉCISION COMMUNE (`deciderOuLire`), et
    //     il est résolu ICI, une fois, avec le chargement de la projection.
    //     Le résoudre dans `build` rejouerait la décision à chaque
    //     reconstruction de l'écran hôte (§18).
    final String type = _typePariAffiche();
    final EtatProjection e = await const PontDoublePronostic().charger(
      course: widget.course,
      reunion: widget.reunion,
      nombreAffiche: widget.nombreAffiche,
      service: widget.service,
    );
    if (!mounted || generation != _generationDemande) return;
    setState(() {
      _etat = e;
      _typePari = type;
    });
  }

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);

    switch (_etat.etat) {
      case EtatChargementProjection.initial:
      case EtatChargementProjection.chargement:
        //   ⚠️ AUCUNE ANIMATION ICI, ET C'EST DÉLIBÉRÉ.
        //
        //   Un `CircularProgressIndicator` par ligne, dans une liste qui en
        //   contient plusieurs, fait clignoter tout l'écran et consomme des
        //   frames à chaque tour — c'est exactement la fluidité que la consigne
        //   demande de préserver. On affiche donc une réserve STATIQUE, de la
        //   taille exacte qu'occupera le contenu : la mise en page ne saute pas
        //   quand la lecture aboutit.
        return Padding(
          padding: const EdgeInsets.symmetric(vertical: 3),
          child: Wrap(
            spacing: 6,
            runSpacing: 4,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: <Widget>[
              Container(
                width: 46,
                height: 6,
                decoration: BoxDecoration(
                  color:
                      theme.colorScheme.outlineVariant.withValues(alpha: 0.5),
                  borderRadius: BorderRadius.circular(3),
                ),
              ),
              for (int i = 0; i < widget.nombreAffiche.clamp(1, 5); i++)
                Container(
                  width: widget.taillePastille,
                  height: widget.taillePastille,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: theme.colorScheme.outlineVariant
                        .withValues(alpha: 0.35),
                  ),
                ),
            ],
          ),
        );

      case EtatChargementProjection.disponible:
        final ProjectionPronostics? p = _etat.projection;
        if (p == null) {
          return _note(context, 'Projection indisponible.');
        }
        //   ── ★ DISPONIBLE MAIS VIDE : UN ÉTAT DISTINCT, EXPLIQUÉ ───────────
        //
        //   ⚠️ DÉFAUT MESURÉ ET CORRIGÉ ICI. Le contrat de production rend
        //      `disponible` avec un classement VIDE quand l'état T₀ est absent
        //      ou illisible : c'est voulu (`projeter` publie alors
        //      `etatReference == manquante | nonIntegre` et un avertissement).
        //      L'ancienne version de ce composant traitait ce cas par le même
        //      message générique que l'absence de donnée, et — plus grave — elle
        //      ne distinguait pas « dépôt indisponible » de « état illisible ».
        //      Les quatre situations sont désormais SÉPARÉES :
        //
        //        · dépôt indisponible  → « aucune référence conservée » ;
        //        · état T₀ absent      → « pas encore de capture » ;
        //        · état T₀ illisible   → « référence ALTÉRÉE », annoncée comme
        //                                telle, jamais masquée ;
        //        · disponible          → les deux lignes.
        //
        //      Dans tous les cas de vacuité : AUCUNE pastille n'est dessinée.
        //      On ne fabrique jamais un second pronostic pour remplir l'écran.
        if (p.ligneInitiale.selection.isEmpty) {
          final String cause;
          switch (p.etatReference) {
            case EtatReferenceInitiale.nonIntegre:
              cause = 'La référence T₀ de cette course est ALTÉRÉE : elle ne '
                  'peut pas être affichée. Aucun pronostic n\'est reconstruit.';
            case EtatReferenceInitiale.manquante:
              cause = 'Aucune référence T₀ n\'a encore été capturée pour cette '
                  'course : la comparaison IA / IA + PMU apparaîtra à la '
                  'première capture.';
            case EtatReferenceInitiale.disponible:
              cause = 'Aucun classement n\'est conservé pour cette course : la '
                  'comparaison IA / IA + PMU apparaîtra à la première capture.';
          }
          return _note(context, cause);
        }
        return _corps(context, p);

      case EtatChargementProjection.identiteIndisponible:
      case EtatChargementProjection.depotIndisponible:
        //   §20 : ces états sont NORMAUX avant la première capture T₀. Ils ne
        //   doivent pas être présentés comme des pannes, ni occuper la place
        //   d'un pronostic. Une seule ligne discrète.
        return _note(
            context,
            'Comparaison IA / IA + PMU disponible après la '
            'première capture T₀ de cette course.');

      case EtatChargementProjection.erreur:
        return _note(
          context,
          _etat.message ?? 'Lecture des pronostics impossible.',
          couleur: theme.colorScheme.error,
        );
    }
  }

  Widget _corps(BuildContext context, ProjectionPronostics p) {
    final ThemeData theme = Theme.of(context);
    final bool verrouille = p.verrouille;
    final String cle = _etat.cleIdentite ?? '';

    //   ★ É9 — LES NOMS AUTHENTIQUES.
    //
    //   `PartantPronostic` ne porte QUE le numéro de programme : c'est la seule
    //   identité de cheval conservée dans les tables `c56_*`. Le nom doit donc
    //   être lu dans la COURSE elle-même, par correspondance de numéro — jamais
    //   inventé, jamais déduit d'un rang. Si un numéro n'existe pas dans la
    //   course (donnée incohérente), AUCUN nom n'est affiché pour lui : on ne
    //   fabrique pas d'identité.
    final Map<String, String> noms = <String, String>{
      for (final ZtPartant pt in widget.course.partants)
        if (pt.numero.trim().isNotEmpty && pt.nom.trim().isNotEmpty)
          pt.numero.trim(): pt.nom.trim(),
    };

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        // ── LIGNE 1 — IA INITIALE. Aucune aura (§17). ─────────────────────
        _LigneCompacte(
          intitule: 'IA',
          partants: p.ligneInitiale.selection,
          afficherAuras: false,
          taillePastille: widget.taillePastille,
          afficherNoms: widget.afficherNoms,
          noms: noms,
          onTape: (String numero) => _expliquer(context, cle, numero),
        ),

        // ══════════════════════════════════════════════════════════════════
        //  ★ AFFICHAGE UNIFIÉ DES PROBABILITÉS — §4, §5, §6, §7, §8
        //
        //  LA LIGNE « Réussite du pari : XX,X % » ET LE BOUTON « Détails IA »
        //  SONT ICI, SOUS LA LIGNE 1 UNIQUEMENT.
        //
        //  ⚠️ §9 : la ligne IA + PMU ne porte NI le bouton, NI les
        //     informations individuelles. Elles ne sont donc rendues qu'UNE
        //     fois, ici, avant la ligne 2.
        //  ⚠️ §10 : l'Arrivée réelle n'est pas touchée — ce bloc s'arrête
        //     avant elle.
        //  ⚠️ Un composant COMMUN, résolu UNE fois par (course, type) : le
        //     panneau fermé ne rejoue aucun calcul (§18).
        // ══════════════════════════════════════════════════════════════════
        const SizedBox(height: 2),
        LigneReussitePariIaDepuisCourse(
          course: widget.course,
          //   Le type de pari du ticket affiché : il vient de la DÉCISION
          //   commune, jamais d'un littéral local.
          typePari: _typePari ?? '',
          couleurTexte: theme.colorScheme.onSurface,
          compact: true,
        ),
        const SizedBox(height: 6),
        // ── LIGNE 2 — IA + PMU. Porte SEULE les auras. ────────────────────
        _LigneCompacte(
          intitule: 'IA+PMU',
          partants: p.lignePmu.selection,
          afficherAuras: true,
          taillePastille: widget.taillePastille,
          afficherNoms: widget.afficherNoms,
          noms: noms,
          onTape: (String numero) => _expliquer(context, cle, numero),
        ),
        const SizedBox(height: 4),
        // ── L'état temporel : verrou T−10 ANNONCÉ, jamais sous-entendu ────
        Row(
          children: <Widget>[
            Icon(
              verrouille ? Icons.lock_outline : Icons.schedule,
              size: 12,
              color: theme.colorScheme.onSurfaceVariant,
            ),
            const SizedBox(width: 4),
            Expanded(
              child: Text(
                verrouille
                    ? 'IA + PMU verrouillé à T−10'
                    : 'IA + PMU susceptible d\'évoluer jusqu\'à T−10',
                style: theme.textTheme.bodySmall?.copyWith(
                  fontSize: 11,
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }

  /// Le type de pari du ticket affiché, lu sur la DÉCISION COMMUNE.
  ///
  /// ⚠️ La consigne (§5) exige que la probabilité affichée soit celle du pari
  ///    RÉELLEMENT concerné. Le type ne peut donc pas être un littéral local
  ///    ni un plafond d'affichage : il vient de `deciderOuLire`, le point
  ///    d'entrée décisionnel unique — exactement comme les dix consommateurs
  ///    du BLOC 1.
  /// ⚠️ Une abstention (« À surveiller », `nbNumeros == 0`) n'a pas de pari :
  ///    on rend le libellé tel quel, et le composant publiera « Non
  ///    disponible » avec son motif plutôt qu'un pourcentage sans objet.
  String _typePariAffiche() {
    final DecisionCourse decision = deciderOuLire(course: widget.course);
    return decision.recommandation.typePari;
  }

  Future<void> _expliquer(
    BuildContext context,
    String cleIdentite,
    String numero,
  ) async {
    if (cleIdentite.isEmpty) return;
    await FenetreExplicationAura.ouvrir(
      context,
      cleIdentite,
      numero,
      service: widget.service,
      dateIso: _etat.dateIso,
      reunion: _etat.reunion,
      course: _etat.course,
    );
  }

  Widget _note(BuildContext context, String texte, {Color? couleur}) {
    final ThemeData theme = Theme.of(context);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Icon(Icons.info_outline,
            size: 13, color: couleur ?? theme.colorScheme.onSurfaceVariant),
        const SizedBox(width: 5),
        Expanded(
          child: Text(
            texte,
            style: theme.textTheme.bodySmall?.copyWith(
              fontSize: 11,
              color: couleur ?? theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ),
      ],
    );
  }
}

/// Une ligne : son intitulé, ses pastilles, et les noms si la place le permet.
class _LigneCompacte extends StatelessWidget {
  const _LigneCompacte({
    required this.intitule,
    required this.partants,
    required this.afficherAuras,
    required this.taillePastille,
    required this.afficherNoms,
    required this.noms,
    required this.onTape,
  });

  final String intitule;
  final List<PartantPronostic> partants;
  final bool afficherAuras;
  final double taillePastille;
  final bool afficherNoms;

  /// Noms authentiques, indexés par numéro de programme, lus dans la COURSE.
  final Map<String, String> noms;

  final void Function(String numero) onTape;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);

    //   ★ POURQUOI UN `Wrap` ET NON UNE `Row`.
    //
    //   La règle de sélection appartient à l'écran hôte, et elle n'est pas
    //   bornée à trois chevaux : `best_bet_screen` suit
    //   `nbNumerosPourTypePari`, donc CINQ chevaux pour un Quinté+. Une `Row`
    //   à espacement fixe déborde alors (bandes jaunes/noires en debug) ou,
    //   pire, si on la contraignait, rognait les derniers numéros.
    //
    //   `Wrap` replie la ligne : AUCUN cheval n'est retiré, AUCUNE pastille
    //   n'est réduite, AUCUN nom n'est tronqué par manque de place. Les deux
    //   pronostics conservent donc exactement la sélection que l'écran exige,
    //   et les auras restent lisibles quelle que soit la largeur de la carte.
    return Wrap(
      spacing: 6,
      runSpacing: 4,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: <Widget>[
        SizedBox(
          width: 46,
          child: Text(
            intitule,
            style: theme.textTheme.labelSmall?.copyWith(
              fontSize: 10,
              fontWeight: FontWeight.w700,
              color: afficherAuras
                  ? theme.colorScheme.primary
                  : theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ),
        ...[
          for (int i = 0; i < partants.length; i++)
            //   ⚠️ Plus d'espacement manuel : `Wrap.spacing` s'en charge, et un
            //      `SizedBox` intercalé deviendrait un élément repliable à part
            //      entière (interligne fantôme en début de ligne repliée).
            _PastilleTapee(
              partant: partants[i],
              afficherAura: afficherAuras,
              taille: taillePastille,
              nom: noms[partants[i].numero.trim()],
              onTape: () => onTape(partants[i].numero),
            ),
        ],
      ],
    );
  }
}

/// Une pastille de numéro, tapable pour ouvrir l'explication.
class _PastilleTapee extends StatelessWidget {
  const _PastilleTapee({
    required this.partant,
    required this.afficherAura,
    required this.taille,
    required this.nom,
    required this.onTape,
  });

  final PartantPronostic partant;
  final bool afficherAura;
  final double taille;

  /// Nom authentique, ou `null` si le numéro n'existe pas dans la course.
  final String? nom;

  final VoidCallback onTape;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);

    //   ★ La pastille est celle d'É8 (`PastilleNumeroAura`) : même halo, mêmes
    //     couleurs de thème, donc une aura jaune ou rouge est identique ici et
    //     dans la fiche course. Aucune variante locale n'est introduite.
    final Widget pastille = PastilleNumeroAura(
      numero: partant.numero,
      aura: afficherAura ? partant.aura : Aura.aucune,
      taille: taille,
    );

    return GestureDetector(
      onTap: onTape,
      behavior: HitTestBehavior.opaque,
      child: nom == null
          ? pastille
          : Column(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                pastille,
                const SizedBox(height: 2),
                SizedBox(
                  width: taille + 18,
                  child: Text(
                    nom!,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    textAlign: TextAlign.center,
                    style: theme.textTheme.bodySmall?.copyWith(
                      fontSize: 9,
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ),
              ],
            ),
    );
  }
}
