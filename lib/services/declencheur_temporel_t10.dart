// ═══════════════════════════════════════════════════════════════════════════
//  CHANTIER 56 / LOT 2 / É5 — RACCORDEMENT 4 (bis)
//  DÉCLENCHEUR TEMPOREL PAR COURSE — CLÔTURE À T−10
//
//  ── LE DÉFAUT MESURÉ QUE CE FICHIER CORRIGE ──────────────────────────────
//
//  La clôture T−10 n'était atteinte QUE par le cycle de rafraîchissement de
//  15 minutes (`DataRefreshService._doRefresh`). Ce n'est pas un déclencheur
//  temporel : c'est une GRANDE MAILLE.
//
//  Cas concret, et il n'est pas théorique :
//
//      départ          15:30
//      T−10 attendu    15:20
//      dernier cycle   15:15   → trop tôt, aucun verrou
//      cycle suivant   15:30   → trop tard, la course est déjà partie
//
//  Le pronostic était donc figé APRÈS le départ, ou pas du tout. Le cycle de
//  15 minutes ne peut pas garantir T−10 : sa période est DEUX FOIS plus
//  grande que la fenêtre utile.
//
//  ── CE QUE CE FICHIER AJOUTE ─────────────────────────────────────────────
//
//  Un minuteur PAR COURSE, armé sur l'instant T−10 EXACT. Il ne fait aucune
//  acquisition : il attend, puis appelle le MÊME `appliquerVerrou` que le
//  reste du dispositif. Aucune règle nouvelle, aucun second calcul.
//
//  ── RÉUTILISATION DES INFRASTRUCTURES EXISTANTES ─────────────────────────
//
//  · `RaccordementT10.appliquerVerrou` / `etatVerrouA` — déjà validés ;
//  · `ClotureTemporellePronostic` — la décision par course, déjà écrite ;
//  · `kFenetreVerrouillageT10` et `kAnneeSentinelleDepart` — les constantes
//    du contrat, jamais recopiées en dur ;
//  · le motif de minuteur unique déjà utilisé par `CoteTrackerService`,
//    `AlertService` et `PlanificateurGainsTardifs` : `Timer.periodic` de
//    surveillance + re-armement. On n'introduit aucun ordonnanceur parallèle.
//
//  ── GARANTIES DEMANDÉES, UNE PAR UNE ────────────────────────────────────
//
//  · déclenchement à T−10 quand l'application fonctionne            ⇒ ARMEMENT
//  · indépendance vis-à-vis d'une acquisition PMU                   ⇒ aucune
//    lecture réseau, aucun abonnement à `PmuProvider` ;
//  · indépendance vis-à-vis de l'écran consulté                     ⇒ service
//    sans dépendance d'interface, démarré à l'amorçage ;
//  · indépendance vis-à-vis des paris                              ⇒ ne lit
//    jamais `user_predictions_v2` ;
//  · changements authentiques d'heure de départ                     ⇒
//    `replanifier` compare la cible et RÉ-ARME si elle a bougé ;
//  · annulation des déclenchements obsolètes                        ⇒ annule
//    le minuteur avant tout ré-armement, et à l'arrêt ;
//  · absence de déclenchements multiples inutiles                   ⇒ une
//    seule clôture par course et par cible ; l'idempotence de
//    `appliquerVerrou` couvre le reste ;
//  · reprise après redémarrage                                      ⇒
//    `replanifier` recalcule tout depuis le programme, aucun état en RAM
//    n'est requis ;
//  · verrouillages manqués application fermée                       ⇒ au
//    démarrage, une course dont T−10 est passé est clôturée
//    IMMÉDIATEMENT, et le RETARD est publié (jamais maquillé).
//
//  ── CE QU'IL NE FAIT JAMAIS ──────────────────────────────────────────────
//
//    · il ne modifie PAS la fréquence historique de rafraîchissement PMU :
//      `DataRefreshService._refreshInterval` reste à 15 minutes ;
//    · il n'ajoute AUCUN polling réseau ;
//    · il ne présente JAMAIS une clôture tardive comme exécutée à T−10 :
//      chaque clôture porte son `retard` mesuré ;
//    · il ne verrouille pas sur une heure de départ inconnue.
//
//  ⚠️ AUCUNE FORMULE, AUCUN POIDS, AUCUN SEUIL, AUCUN CRITÈRE N'EST TOUCHÉ.
// ═══════════════════════════════════════════════════════════════════════════

import 'dart:async';

import 'package:flutter/foundation.dart';

import '../data/connaissances/_adapters/depot_sqlite.dart';
// ★ L'ALGORITHME D'IDENTITÉ EST LE MÊME QUE CELUI DE LA CLÔTURE. Le recopier
//   ici créerait une seconde vérité sur « la même course ».
import '../data/connaissances/_core/identifiants.dart' show cleCourseIdentite;
import '../models/zt_models.dart';
import 'adaptateur_identite_t0.dart' show dateIsoDepuisDdmmyyyy;
import 'cloture_temporelle_pronostic.dart';
import 'lecture_externe_t0.dart' show kFenetreVerrouillageT10;
import 'raccordement_t10.dart' show kAnneeSentinelleDepart;

/// Ce qu'un armement a décidé pour une course.
enum EtatArmement {
  /// Le départ est inconnu : rien n'est armé, et ce n'est pas une erreur.
  departIndetermine,

  /// T−10 est encore à venir : un minuteur est armé sur l'instant exact.
  arme,

  /// T−10 est déjà passé : la clôture est demandée IMMÉDIATEMENT, avec son
  /// retard mesuré. C'est le cas « application fermée au moment du T−10 ».
  rattrapageImmediat,

  /// La course est déjà partie depuis plus de [_delaiDeGraceApresDepart] :
  /// on ne verrouille plus, on le DIT.
  tropTardif,
}

/// Résultat d'un armement, pour une course.
class ArmementCourse {
  const ArmementCourse({
    required this.libelle,
    required this.etat,
    required this.cibleT10,
    this.delai = Duration.zero,
    this.retard = Duration.zero,
    this.motif = '',
  });

  final String libelle;
  final EtatArmement etat;

  /// Instant T−10 calculé, ou `null` si le départ est indéterminé.
  final DateTime? cibleT10;

  /// Délai armé à partir de l'instant de planification.
  final Duration delai;

  /// Retard déjà accumulé au moment de l'armement (0 si T−10 est à venir).
  ///
  /// ★ C'est ce champ qui empêche de présenter un rattrapage comme une
  ///   clôture à l'heure.
  final Duration retard;

  final String motif;

  @override
  String toString() => 'ArmementCourse($libelle, ${etat.name}, '
      'delai=${delai.inSeconds}s, retard=${retard.inSeconds}s)';
}

/// Déclencheur temporel PAR COURSE de la clôture T−10.
///
/// Un seul minuteur par course, ré-armé à chaque planification. Il ne conserve
/// aucun état en base : son état est le programme + les minuteurs.
class DeclencheurTemporelT10 {
  DeclencheurTemporelT10({
    DepotSqlite? depot,
    ClotureTemporellePronostic? cloture,
    DateTime Function()? horloge,
  })  : _cloture = cloture ?? ClotureTemporellePronostic(depot: depot),
        _horloge = horloge ?? DateTime.now,
        // Sûreté de dernier recours : à l'échéance armée, l'appel direct est
        // la VOIE NOMINALE. Le balayage périodique n'existe que pour couvrir
        // un minuteur qui n'aurait pas été armé (programme arrivé juste après
        // la planification). Il est donc LARGE, et il ne se substitue pas au
        // déclenchement exact.
        _periodeBalayage = const Duration(minutes: 1);

  /// Le dépôt est porté par [_cloture] : il n'est pas dupliqué ici. Un second
  /// champ alimenterait l'illusion d'un second chemin d'écriture.
  final ClotureTemporellePronostic _cloture;
  final DateTime Function() _horloge;

  /// Période du balayage de couverture. Ce N'EST PAS le déclenchement :
  /// le déclenchement est le minuteur armé sur T−10 exact.
  final Duration _periodeBalayage;

  /// Au-delà de ce retard, on ne verrouille plus : la course est courue.
  ///
  /// ⚠️ VALEUR DE PRUDENCE, DÉCLARÉE, ET NON UN SEUIL MÉTIER. Elle n'entre
  ///    dans aucun calcul : elle décide seulement s'il est encore sensé de
  ///    figer un pronostic. Un verrou posé deux heures après le départ ne
  ///    protégerait plus rien et prétendrait figer un passé.
  static const Duration _delaiDeGraceApresDepart = Duration(hours: 2);

  /// Un minuteur par clé d'identité.
  final Map<String, Timer> _minuteurs = <String, Timer>{};

  /// Cible T−10 par clé d'identité : sert à ANNULER un armement devenu
  /// obsolète quand l'heure de départ change réellement.
  final Map<String, DateTime> _cibles = <String, DateTime>{};

  /// Courses déjà clôturées par CE déclencheur, avec la cible utilisée.
  ///
  /// ⚠️ Ce n'est PAS un cache de décision : c'est ce qui évite de redemander
  ///    une clôture dont on sait déjà qu'elle a abouti. Un report de départ
  ///    change la cible et lève donc cette marque — sans quoi un report ne
  ///    serait jamais pris en compte.
  final Map<String, DateTime> _dejaCloture = <String, DateTime>{};

  Timer? _balayage;

  /// Nombre de clôtures RÉELLEMENT demandées par ce déclencheur (diagnostic).
  int get nbDeclenchements => _nbDeclenchements;
  int _nbDeclenchements = 0;

  /// Nombre de minuteurs actuellement armés (diagnostic).
  int get nbArmes => _minuteurs.length;

  /// Vrai si un minuteur est armé pour cette clé (diagnostic).
  bool estArme(String cleIdentite) => _minuteurs.containsKey(cleIdentite);

  /// Cible T−10 armée pour cette clé, ou `null` (diagnostic).
  DateTime? cibleArmee(String cleIdentite) => _cibles[cleIdentite];

  // ══════════════════════════════════════════════════════════════════════
  //  PLANIFICATION
  // ══════════════════════════════════════════════════════════════════════

  /// (Re)planifie la clôture de TOUTES les courses du programme fourni.
  ///
  /// Idempotente : deux appels successifs sur le même programme n'arment
  /// qu'UNE fois par course et par cible. Un changement AUTHENTIQUE d'heure
  /// de départ annule l'ancien armement et en pose un nouveau.
  ///
  /// Rend le détail par course, pour que l'appelant (et la contre-épreuve)
  /// puisse vérifier chaque décision individuellement.
  Future<List<ArmementCourse>> replanifier({
    required List<ZtReunion> reunions,
  }) async {
    final DateTime maintenant = _horloge();
    final List<ArmementCourse> detail = <ArmementCourse>[];
    final Set<String> vues = <String>{};

    for (final ZtReunion r in reunions) {
      final String? dateIso = dateIsoDepuisDdmmyyyy(r.dateStr);
      if (dateIso == null) continue;

      for (final ZtCourse c in r.courses) {
        final String libelle = '${r.code}/C${c.numCourse}';
        final String cle = _cleIdentite(dateIso, r, c);
        vues.add(cle);

        final DateTime? depart = _departFiable(c);
        if (depart == null) {
          _annuler(cle);
          detail.add(ArmementCourse(
            libelle: libelle,
            etat: EtatArmement.departIndetermine,
            cibleT10: null,
            motif: 'départ inexploitable (sentinelle) : aucun armement sur une '
                'heure inventée',
          ));
          continue;
        }

        final DateTime cible = depart.subtract(kFenetreVerrouillageT10);

        // ── CHANGEMENT AUTHENTIQUE D'HEURE DE DÉPART ────────────────────
        // La cible enregistrée diffère : l'armement en cours est OBSOLÈTE.
        // On l'annule AVANT d'en poser un autre — sinon deux minuteurs
        // déclencheraient pour la même course.
        final DateTime? cibleEnregistree = _cibles[cle];
        final bool report = cibleEnregistree != null &&
            cibleEnregistree != cible;
        if (report) {
          _annuler(cle);
          _dejaCloture.remove(cle);
          if (kDebugMode) {
            debugPrint('[T10] $libelle : départ REPORTÉ '
                '« ${cibleEnregistree.toUtc().toIso8601String()} » → '
                '« ${cible.toUtc().toIso8601String()} », armement révisé');
          }
        }

        // ── DÉJÀ CLÔTURÉE POUR CETTE CIBLE ──────────────────────────────
        if (_dejaCloture[cle] == cible) {
          detail.add(ArmementCourse(
            libelle: libelle,
            etat: EtatArmement.arme,
            cibleT10: cible,
            motif: 'déjà clôturée pour cette cible : aucun second déclenchement',
          ));
          continue;
        }

        final Duration delai = cible.difference(maintenant);
        final Duration depuisDepart = maintenant.difference(depart);

        // ── T−10 DÉJÀ PASSÉ ─────────────────────────────────────────────
        if (delai <= Duration.zero) {
          if (depuisDepart > _delaiDeGraceApresDepart) {
            _annuler(cle);
            detail.add(ArmementCourse(
              libelle: libelle,
              etat: EtatArmement.tropTardif,
              cibleT10: cible,
              retard: -delai,
              motif: 'course partie depuis ${depuisDepart.inMinutes} min : '
                  'figer un pronostic maintenant ne protégerait plus rien. '
                  'Aucun verrou n\'est posé, et aucune clôture tardive n\'est '
                  'présentée comme ponctuelle.',
            ));
            continue;
          }
          // ★ RATTRAPAGE — l'application était fermée à T−10, ou vient de
          //   démarrer. On clôture MAINTENANT, et le retard est publié.
          detail.add(ArmementCourse(
            libelle: libelle,
            etat: EtatArmement.rattrapageImmediat,
            cibleT10: cible,
            retard: -delai,
            motif: 'T−10 dépassé de ${(-delai).inSeconds} s (application '
                'absente ou programme découvert tardivement) : clôture '
                'demandée immédiatement, retard mesuré et PUBLIÉ',
          ));
          await _cloturerMaintenant(cle: cle, course: c, reunion: r, cible: cible);
          continue;
        }

        // ── T−10 À VENIR : ARMEMENT SUR L'INSTANT EXACT ─────────────────
        _annuler(cle);
        _cibles[cle] = cible;
        _minuteurs[cle] = Timer(delai, () {
          // Le minuteur ne fait QUE demander la clôture ; il n'en décide rien.
          _minuteurs.remove(cle);
          unawaited(_cloturerMaintenant(
            cle: cle,
            course: c,
            reunion: r,
            cible: cible,
          ));
        });
        detail.add(ArmementCourse(
          libelle: libelle,
          etat: EtatArmement.arme,
          cibleT10: cible,
          delai: delai,
          motif: 'minuteur armé sur T−10 exact '
              '(« ${cible.toUtc().toIso8601String()} »), dans '
              '${delai.inSeconds} s',
        ));
      }
    }

    // ── Courses DISPARUES du programme : leur armement est obsolète ─────
    final List<String> aRetirer = <String>[
      for (final String cle in _minuteurs.keys)
        if (!vues.contains(cle)) cle,
    ];
    for (final String cle in aRetirer) {
      _annuler(cle);
    }

    return detail;
  }

  /// Démarre le balayage de COUVERTURE.
  ///
  /// ⚠️ Ce balayage n'est PAS le déclenchement. Le déclenchement est le
  ///    minuteur armé sur T−10 exact. Le balayage ne sert qu'à réparer un
  ///    armement manquant — par exemple un programme arrivé après la
  ///    planification. Sa période est donc volontairement large.
  void demarrerBalayage({
    required List<ZtReunion> Function() programme,
  }) {
    _balayage?.cancel();
    _balayage = Timer.periodic(_periodeBalayage, (_) {
      unawaited(replanifier(reunions: programme()));
    });
  }

  /// Arrête tout : balayage et minuteurs. À appeler au `dispose`.
  void arreter() {
    _balayage?.cancel();
    _balayage = null;
    for (final Timer t in _minuteurs.values) {
      t.cancel();
    }
    _minuteurs.clear();
  }

  /// Annule l'armement d'une course, SANS toucher à son verrou déjà posé.
  void _annuler(String cle) {
    _minuteurs.remove(cle)?.cancel();
    _cibles.remove(cle);
  }

  bool _enCours = false;

  /// Demande la clôture d'UNE course. Aucune exception ne remonte.
  ///
  /// ★ DISTINCTION CRITIQUE : [cible] est la CIBLE PLANIFIÉE (T−10 calculé à
  ///   partir de l'heure de départ), mais l'INSTANT transmis au service de
  ///   clôture est l'HEURE RÉELLE de l'horloge. Passer `cible` comme instant
  ///   écrirait dans `c56_verrou.instant_verrouillage` une heure ANTÉRIEURE à
  ///   l'écriture réelle — c'est-à-dire antidater un verrou. Un verrou posé
  ///   40 s en retard doit porter son heure vraie ET son retard mesuré.
  ///
  /// ★ Si l'appel survient AVANT T−10 (minuteur qui aurait tiré trop tôt), le
  ///   service rend `encoreOuvert` : rien n'est écrit, aucune marque n'est
  ///   posée, et le minuteur est ré-armé sur le temps restant.
  Future<void> _cloturerMaintenant({
    required String cle,
    required ZtCourse course,
    required ZtReunion reunion,
    required DateTime cible,
  }) async {
    // Un seul traitement à la fois : deux clôtures concurrentes sur le même
    // dépôt n'ont aucun intérêt et brouilleraient la mesure du retard.
    if (_enCours) return;
    _enCours = true;
    final DateTime instantReel = _horloge();
    _nbDeclenchements++;
    try {
      final ResultatCloture res = await _cloture.appliquerCourse(
        course: course,
        dateStrReunion: reunion.dateStr,
        reunion: _numeroReunion(reunion),
        instant: instantReel,
      );
      final IssueCloture? issue =
          res.issues.values.isEmpty ? null : res.issues.values.first;

      // ★ La marque n'est posée QUE si la clôture a réellement abouti ou était
      //   déjà posée. Sur un échec ou une attente, on ne marque rien : le
      //   balayage doit pouvoir réessayer.
      if (issue == IssueCloture.verrouPose ||
          issue == IssueCloture.verrouDejaPose) {
        _dejaCloture[cle] = cible;
      } else if (issue == IssueCloture.encoreOuvert) {
        // Le minuteur a tiré trop tôt (horloge avancée, cible recalculée) :
        // on ré-arme sur le temps restant au lieu d'abandonner la course.
        final Duration reste = cible.difference(instantReel);
        if (reste > Duration.zero) {
          _minuteurs[cle]?.cancel();
          _cibles[cle] = cible;
          _minuteurs[cle] = Timer(reste, () {
            _minuteurs.remove(cle);
            unawaited(_cloturerMaintenant(
              cle: cle,
              course: course,
              reunion: reunion,
              cible: cible,
            ));
          });
        }
      }

      if (kDebugMode) {
        final Duration retard = instantReel.difference(cible);
        debugPrint('[T10] clôture demandée pour $cle : cible '
            '« ${cible.toUtc().toIso8601String()} », décision réelle '
            '« ${instantReel.toUtc().toIso8601String()} » '
            '(retard ${retard.isNegative ? "—" : "${retard.inSeconds}s"}) → $res');
      }
    } catch (e) {
      // Un échec de clôture ne doit jamais interrompre l'application.
      if (kDebugMode) debugPrint('[T10] clôture impossible pour $cle : $e');
    } finally {
      _enCours = false;
    }
  }

  /// Heure de départ UTILISABLE, ou `null`.
  ///
  /// MÊME règle que `ClotureTemporellePronostic` : la sentinelle `2000` de
  /// `ZtCourse.heureDateTime` n'est pas une heure.
  static DateTime? _departFiable(ZtCourse course) {
    final DateTime h = course.heureDateTime;
    if (h.year == kAnneeSentinelleDepart) return null;
    return h;
  }

  static int _numeroReunion(ZtReunion r) =>
      int.tryParse(r.code.replaceAll(RegExp(r'[^0-9]'), '')) ?? 0;

  static String _cleIdentite(String dateIso, ZtReunion r, ZtCourse c) {
    return cleCourseIdentite(
      dateCourse: dateIso,
      reunion: _numeroReunion(r),
      course: c.numCourse,
    );
  }
}
