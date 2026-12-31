// ═══════════════════════════════════════════════════════════════════════════
//  CHANTIER 56 / LOT 3 / É9 — SOURCE COMMUNE DES PROJECTIONS
// ═══════════════════════════════════════════════════════════════════════════
///
///  RÔLE
///  ────
///  Résoudre le problème de partage des données entre les consommateurs (§3
///  de la consigne d'É9) : une seule lecture de la projection COMPLÈTE par
///  course et par état de données, puis extraction de la sélection propre à
///  chaque écran.
///
///  ── CE QUE CETTE SOURCE NE FAIT PAS ───────────────────────────────────────
///
///   • elle ne calcule AUCUN score, rang, aura, situation ni verrou : c'est
///     `ProjectionPronosticsService` qui projette, ici comme ailleurs ;
///   • elle n'ouvre AUCUN stockage parallèle : elle lit le dépôt structuré de
///     production (`PontElo.instance.depotPourSauvegarde`) ;
///   • elle ne fabrique AUCUN classement manquant : une identité non résolue
///     ou un dépôt absent publient un état explicite, jamais une projection
///     vide présentée comme un résultat.
///
///  ── LA CLÉ DE CACHE, ET POURQUOI ELLE N'EST PAS « LA COURSE SEULE » ───────
///
///  §3 interdit un cache indexé uniquement par course : un TOP3 ne doit jamais
///  être rendu à un consommateur demandant un TOP5. La clé retenue est donc
///  `(clé d'identité, profondeur chargée)` : la valeur mémorisée est la
///  projection COMPLÈTE découpée à la plus grande profondeur demandée sur
///  cette course. Un appelant demandant MOINS de chevaux est servi par
///  `decouper(n)` — sous-liste, sans recalcul. Un appelant demandant PLUS
///  déclenche un rechargement à sa profondeur, jamais un service tronqué.
///
///  ⚠️ Ce n'est pas un cache « de projections limitées » : la valeur mise en
///     cache est toujours la projection la PLUS PROFONDE connue pour cette
///     course, et le découpage est une opération pure sur des objets partagés.
///
///  ── L'INVALIDATION ────────────────────────────────────────────────────────
///
///  Une projection est valable tant que l'état de données n'a pas changé. Trois
///  événements l'invalident, et ils sont TOUS réutilisés de l'existant :
///
///   ① `invaliderTout()` est appelé par le reset complet, à côté des autres
///      vidages de caches RAM (`BackupService.reinitialiserComplet`) ;
///   ② `invaliderTout()` est appelé à l'ouverture d'une restauration, par le
///      même point que les autres caches (`CoordinationRestauration`) ;
///   ③ après écriture effective d'un B ou d'un verrou T−10, le producteur
///      invalide la seule course concernée. Le pont prévient ses vues montées.
///      Chaque lecture antérieure à cette invalidation est écartée.
///
///  ⚠️ Aucune horloge propre n'est introduite : la durée de vie d'une entrée
///     est bornée par ces invalidations, et non par un `Timer` qui
///     introduirait une seconde vérité temporelle.
///
///  ── LA LIBÉRATION DES RESSOURCES ─────────────────────────────────────────
///
///  La source ne s'abonne à aucun producteur et n'arme aucun Timer.
///  Les vues montées écoutent uniquement les publications de leur course
///  via le pont et retirent leur écoute dans dispose(). invaliderTout()
///  libère les projections et détache les lectures antérieures.
// ═══════════════════════════════════════════════════════════════════════════
library;

import 'package:flutter/foundation.dart';

import '../data/connaissances/_adapters/depot_sqlite.dart';
import '../data/connaissances/_adapters/pont_elo.dart';
import '../models/zt_models.dart';
import 'adaptateur_identite_t0.dart';
import 'projection_pronostics_pmu.dart';

/// L'état d'une demande de projection adressée à la source commune.
///
/// ⚠️ Ces états sont ceux du PONT existant (`PontDoublePronostic`), réutilisés
///    sans en inventer de nouveaux : un écran qui sait déjà traiter
///    `identiteIndisponible` n'a rien à apprendre.
enum EtatSourceProjection {
  /// La projection est disponible (découpée à la profondeur demandée).
  disponible,

  /// L'identité de la course n'a pas pu être résolue. Aucune projection n'est
  /// tentée, et aucune clé n'est inventée.
  identiteIndisponible,

  /// Le dépôt structuré n'est pas ouvert : aucune donnée `c56_*` n'existe.
  /// C'est l'état normal d'une application qui vient de démarrer.
  depotIndisponible,

  /// La lecture a échoué. La cause est publiée dans `message`.
  erreur,
}

/// Le résultat d'une demande : soit une projection, soit un état explicite.
class ResultatSourceProjection {
  const ResultatSourceProjection({
    required this.etat,
    this.projection,
    this.cleIdentite,
    this.message,
    this.depuisCache = false,
    this.profondeurChargee = 0,
  });

  final EtatSourceProjection etat;

  /// `null` dès que `etat != disponible`. Jamais une projection vide déguisée
  /// en résultat.
  final ProjectionPronostics? projection;

  final String? cleIdentite;
  final String? message;

  /// `true` si le résultat provient d'une entrée déjà chargée (diagnostic et
  /// contre-épreuve : c'est ce qui prouve que la lecture n'a pas été refaite).
  final bool depuisCache;

  /// Profondeur de la projection mémorisée pour cette course.
  final int profondeurChargee;

  bool get estDisponible => etat == EtatSourceProjection.disponible;

  const ResultatSourceProjection.identiteIndisponible(this.message)
      : etat = EtatSourceProjection.identiteIndisponible,
        projection = null,
        cleIdentite = null,
        depuisCache = false,
        profondeurChargee = 0;

  const ResultatSourceProjection.depotIndisponible()
      : etat = EtatSourceProjection.depotIndisponible,
        projection = null,
        cleIdentite = null,
        message = null,
        depuisCache = false,
        profondeurChargee = 0;

  const ResultatSourceProjection.echec(this.message, this.cleIdentite)
      : etat = EtatSourceProjection.erreur,
        projection = null,
        depuisCache = false,
        profondeurChargee = 0;
}

/// Une entrée de cache : la projection complète et sa profondeur.
class _Entree {
  const _Entree({required this.projection, required this.profondeur});
  final ProjectionPronostics projection;
  final int profondeur;
}

/// La source commune. Un seul point de lecture pour tous les consommateurs.
///
/// ⚠️ AUCUNE règle métier. Aucune écriture. Aucun état d'abonnement.
class SourceProjections {
  SourceProjections._();

  /// Le singleton partagé par les écrans de production.
  static final SourceProjections instance = SourceProjections._();

  final Map<String, _Entree> _cache = <String, _Entree>{};

  // Revision de la seule projection persistée modifiée, jamais un second classement.
  final ValueNotifier<({String cle, int revision})?> _actualisations =
      ValueNotifier<({String cle, int revision})?>(null);
  ValueListenable<({String cle, int revision})?> get actualisations => _actualisations;
  int _revision = 0;
  int _generationGlobale = 0;
  final Map<String, int> _revisions = <String, int>{};


  /// ★ LECTURES EN VOL, PAR COURSE.
  ///
  /// ⚠️ DÉFAUT MESURÉ ET CORRIGÉ ICI : deux consommateurs montés SIMULTANÉMENT
  ///    pour la même course (cas réel : l'Accueil et une liste de courses sont
  ///    construits dans la même frame) déclenchaient DEUX lectures SQLite
  ///    complètes. Le cache ne pouvait pas les éviter : il ne contient encore
  ///    rien, puisque la première lecture n'a pas abouti. La consigne exige
  ///    précisément d'« éviter les lectures SQLite redondantes ».
  ///
  ///    Une demande qui trouve une lecture déjà en vol pour la même course
  ///    ATTEND celle-ci au lieu d'en lancer une seconde. Le résultat mis en
  ///    cache est ensuite découpé selon la règle de chaque appelant : les deux
  ///    reçoivent leur propre sélection, extraite du MÊME classement.
  ///
  ///    ⚠️ Le partage est indexé par la SEULE clé d'identité, et c'est
  ///       volontaire : `projeter` renvoie TOUJOURS le classement complet,
  ///       `nombreAffiche` n'en découpant que la sélection. Deux appelants de
  ///       profondeurs différentes attendent donc la même lecture, sans jamais
  ///       qu'un TOP3 soit servi à un TOP5 — c'est `decouper(n)` qui applique
  ///       la règle de chacun.
  final Map<String, Future<ProjectionPronostics>> _enVol =
      <String, Future<ProjectionPronostics>>{};

  /// Nombre de lectures réelles effectuées (diagnostic et contre-épreuves).
  ///
  /// ★ C'est cette valeur qui permet de démontrer qu'un second consommateur
  ///   NE relit PAS : elle n'augmente pas quand le cache sert.
  int lecturesReelles = 0;

  /// Nombre de lectures réelles TERMINÉES (abouties ou en échec).
  ///
  /// Distinct de [lecturesReelles], qui compte les lectures LANCÉES. Aucune
  /// règle métier ne s'appuie sur cette valeur : c'est un compteur de
  /// diagnostic, qui permet à une contre-épreuve d'établir qu'une lecture
  /// n'est PLUS en vol — donc qu'un minuteur de verrou SQLite armé autour
  /// d'elle ne peut plus rester en attente.
  int lecturesTerminees = 0;

  /// Nombre de services rendus depuis le cache.
  int servicesDepuisCache = 0;

  @visibleForTesting
  int get tailleCache => _cache.length;

  /// Vrai si AU MOINS une lecture réelle est EN VOL pour le moment.
  ///
  /// Purement diagnostic : aucune règle métier ne le lit. Il permet à une
  /// contre-épreuve d'ÉTABLIR qu'une lecture est terminée, au lieu de
  /// supposer qu'un délai a suffi.
  @visibleForTesting
  bool get aDesLecturesEnVol => _enVol.isNotEmpty;

  @visibleForTesting
  bool aUneEntree(String cleIdentite) => _cache.containsKey(cleIdentite);

  /// Fabrique du service : `null` ⇒ dépôt de production.
  ProjectionPronosticsService? _serviceForce;

  /// Force le service (tests, et uniquement les tests).
  @visibleForTesting
  set servicePourTest(ProjectionPronosticsService? s) => _serviceForce = s;

  /// Lecture forcée sur un service explicite, pour UN appel.
  ///
  /// Distinct de [servicePourTest] : il ne subsiste rien après l'appel, donc
  /// un consommateur de production ne peut pas hériter d'un service de test.
  ProjectionPronosticsService? _serviceImpose;

  /// Impose un service pour le prochain [obtenir] seulement.
  ///
  /// ★ C'est ce que reçoit `PontDoublePronostic.charger(service: …)` : le
  ///   paramètre historique des tests est honoré sans exposer un réglage
  ///   `@visibleForTesting` hors du paquet services, et sans effet de bord
  ///   persistant sur les autres consommateurs.
  Future<ResultatSourceProjection> obtenirAvecService({
    required ZtCourse course,
    ZtReunion? reunion,
    required int nombreAffiche,
    required ProjectionPronosticsService? service,
  }) async {
    _serviceImpose = service;
    try {
      return await obtenir(
        course: course,
        reunion: reunion,
        nombreAffiche: nombreAffiche,
      );
    } finally {
      _serviceImpose = null;
    }
  }

  /// Oublie TOUTES les entrées. Appelé par le reset et la restauration.
  ///
  /// ⚠️ N'efface aucune donnée persistée : seuls des objets en mémoire.
  void invaliderTout() {
    _generationGlobale++;
    _revisions.clear();
    _cache.clear();
    //   ★ Les lectures EN VOL sont oubliées AUSSI : une lecture lancée avant
    //     l'invalidation ne doit plus pouvoir être attendue après. Sans cela,
    //     un écran rouvert juste après un reset ou une restauration aurait
    //     partagé l'attente d'une lecture portant l'état d'AVANT.
    //     ⚠️ On ne les « annule » pas : une `Future` Dart ne s'annule pas. On
    //        les DÉTACHE, et le `identical(...)` du `finally` empêche qu'une
    //        lecture périmée retire l'entrée de la lecture qui l'a remplacée.
    _enVol.clear();
    if (kDebugMode) {
      debugPrint('[SourceProjections] cache et lectures en vol vidés '
          '(reset ou restauration)');
    }
  }

  /// Oublie UNE course (une nouvelle projection vient d'être publiée).
  void invalider(String cleIdentite) {
    _revisions[cleIdentite] = ++_revision;
    _cache.remove(cleIdentite);
    _enVol.remove(cleIdentite);
    _actualisations.value = (cle: cleIdentite, revision: _revision);
  }

  /// Demande la projection d'une course, découpée à [nombreAffiche] chevaux.
  ///
  /// [nombreAffiche] est TOUJOURS la règle de l'écran appelant (§5) : la source
  /// ne normalise jamais ce nombre et ne le remplace jamais par un défaut.
  Future<ResultatSourceProjection> obtenir({
    required ZtCourse course,
    ZtReunion? reunion,
    required int nombreAffiche,
  }) async {
    // ── 1. L'identité, par la fabrique de PRODUCTION (aucune réimplémentation)
    final ResolutionIdentiteT0 resolution =
        resoudreIdentiteT0(course: course, reunion: reunion);
    final IdentiteCourseT0? identite = resolution.identite;
    if (identite == null) {
      return ResultatSourceProjection.identiteIndisponible(
        resolution.diagnosticRefus ??
            'Identité de course indisponible : aucune projection n\'est '
                'possible sans date et sans ancre authentiques.',
      );
    }
    final String cle = identite.cleIdentite;
    final int generation = _generationGlobale;
    final int revision = _revisions[cle] ?? 0;
    bool lectureCourante() =>
        generation == _generationGlobale && revision == (_revisions[cle] ?? 0);


    // ── 2. Le cache, SI ET SEULEMENT SI sa profondeur suffit.
    final _Entree? entree = _cache[cle];
    if (entree != null && entree.projection.peutServir(nombreAffiche)) {
      servicesDepuisCache++;
      return ResultatSourceProjection(
        etat: EtatSourceProjection.disponible,
        projection: entree.projection.decouper(nombreAffiche),
        cleIdentite: cle,
        depuisCache: true,
        profondeurChargee: entree.profondeur,
      );
    }

    // ── 3. Le dépôt de production, résolu AU MOMENT DE L'USAGE.
    final DepotSqlite? depot = PontElo.instance.depotPourSauvegarde;
    if (depot == null) {
      return const ResultatSourceProjection.depotIndisponible();
    }

    // ── 4. La lecture réelle — MUTUALISÉE si elle est déjà en vol.
    final ProjectionPronosticsService service = _serviceImpose ??
        _serviceForce ??
        ProjectionPronosticsService(depot: depot);
    final int profondeur = nombreAffiche > 0 ? nombreAffiche : 1;
    try {
      //   ── 4.a UNE LECTURE DÉJÀ EN VOL POUR CETTE COURSE EST ATTENDUE ─────
      //
      //   ★ Deux demandes SIMULTANÉES et COMPATIBLES (même clé d'identité, donc
      //     même course et même état de données) partagent la lecture en cours.
      //     Sans cela, l'Accueil et une liste construite dans la même frame
      //     déclenchaient deux lectures SQLite complètes des mêmes états.
      //
      //   ⚠️ Ce qui rend le partage SÛR : `projeter` renvoie TOUJOURS le
      //      classement COMPLET ; `nombreAffiche` n'en découpe que la sélection.
      //      Deux appelants de profondeurs différentes (TOP3 et TOP5) peuvent
      //      donc attendre la même lecture sans jamais qu'un TOP3 soit servi à
      //      un TOP5 : chacun reçoit `decouper(n)` plus bas.
      //
      //   ⚠️ Ce qui l'empêche de confondre deux courses : la table est indexée
      //      par `cleIdentite`, qui encode date + réunion + course. Deux courses
      //      distinctes ne peuvent pas partager une entrée.
      //
      //   ⚠️ Ce qui empêche la réintroduction d'un état antérieur : toute
      //      invalidation (`invaliderTout`, reset, restauration) vide AUSSI la
      //      table des lectures en vol. Une lecture lancée AVANT l'invalidation
      //      ne peut donc plus être attendue APRÈS.
      Future<ProjectionPronostics>? enVol = _enVol[cle];
      if (enVol == null) {
        lecturesReelles++;
        enVol = service.projeter(
          cleIdentite: cle,
          nombreAffiche: profondeur,
        );
        _enVol[cle] = enVol;
        //   ★ COMPTEUR DE TERMINAISON — purement diagnostique, aucune règle
        //     métier ne le lit. Il porte sur la lecture LANCÉE ici, et sur
        //     elle seule : plusieurs appelants qui attendent la même lecture
        //     en vol ne le font donc pas avancer plusieurs fois.
        //
        //     Pourquoi il existe : pendant qu'une lecture SQLite est EN VOL,
        //     `sqflite_common` arme un minuteur d'avertissement de verrou
        //     (`lockWarningDuration`, 10 s). Ce minuteur n'a donc plus
        //     d'objet dès que la lecture est TERMINÉE — et c'est précisément
        //     ce fait qu'une contre-épreuve doit pouvoir établir avant de
        //     conclure, au lieu de compter sur un délai fixe.
        enVol
            .then<void>((_) {}, onError: (Object _) {})
            .whenComplete(() {
          lecturesTerminees++;
        }).ignore();
      }
      final ProjectionPronostics p;
      try {
        p = await enVol;
      } finally {
        //   ⚠️ LIBÉRATION DANS TOUS LES CAS — succès, échec, ou invalidation
        //      survenue pendant l'attente. Une entrée retirée ici est la SEULE
        //      qui corresponde à cette lecture : si une invalidation a déjà vidé
        //      la table et qu'une nouvelle lecture a pris la place, on ne retire
        //      pas la nouvelle (d'où le contrôle d'identité ci-dessous).
        if (identical(_enVol[cle], enVol)) {
          _enVol.remove(cle);
        }
      }
      // On ne mémorise QUE ce qui peut servir : une projection sans classement
      // n'a aucune profondeur et serait resservie à tort.
      //
      // ⚠️ CORRECTION MESURÉE DANS CE TOUR. La profondeur mémorisée était la
      //    profondeur DEMANDÉE (`nombreAffiche`). C'était un chiffre NOMINAL,
      //    pas la capacité réelle : la projection rendue porte toujours le
      //    classement complet, donc elle peut servir TOUTE profondeur jusqu'à
      //    `profondeurDisponible`. Publier 3 pour une projection capable de 16
      //    faisait croire à une insuffisance inexistante (et une assertion de
      //    contre-épreuve l'a démontré). On mémorise donc la capacité RÉELLE.
      //    Aucune règle métier n'est ajoutée : c'est la longueur des classements
      //    que le service a lui-même produits.
      if (!lectureCourante()) {
        return ResultatSourceProjection.echec('Lecture remplacée par une actualisation.', cle);
      }
      final int capacite = p.profondeurDisponible;
      if (capacite > 0) {
        _cache[cle] = _Entree(projection: p, profondeur: capacite);
      } else {
        _cache.remove(cle);
      }
      return ResultatSourceProjection(
        etat: EtatSourceProjection.disponible,
        projection: p.decouper(nombreAffiche),
        cleIdentite: cle,
        depuisCache: false,
        profondeurChargee: capacite,
      );
    } catch (e) {
      // Une erreur de lecture est PUBLIÉE, jamais absorbée en silence : un
      // écran doit pouvoir distinguer « rien à afficher » d'une panne.
      //   ⚠️ La libération de la lecture en vol a déjà eu lieu dans le
      //      `finally` ci-dessus : rien n'est retenu après un échec, donc un
      //      appel ultérieur RÉESSAIE réellement au lieu d'attendre une lecture
      //      morte.
      if (lectureCourante()) _cache.remove(cle);
      if (kDebugMode) {
        debugPrint('[SourceProjections] lecture impossible sur $cle : $e');
      }
      return ResultatSourceProjection.echec(
        'Lecture des pronostics impossible : $e',
        cle,
      );
    }
  }
}
