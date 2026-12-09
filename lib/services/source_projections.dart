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
///   ③ chaque nouvelle projection d'une course remplace l'entrée précédente
///      de cette course (une seule entrée par identité, jamais deux états).
///
///  ⚠️ Aucune horloge propre n'est introduite : la durée de vie d'une entrée
///     est bornée par ces invalidations, et non par un `Timer` qui
///     introduirait une seconde vérité temporelle.
///
///  ── LA LIBÉRATION DES RESSOURCES ─────────────────────────────────────────
///
///  Aucun abonnement n'est posé, aucun `Stream` n'est écouté, aucun `Timer`
///  n'est armé. La source ne détient que des objets immuables en mémoire, et
///  `invaliderTout()` les libère. Il n'y a donc rien à `dispose()` : c'est
///  volontaire, et c'est ce qui garantit l'absence de fuite à la fermeture
///  des écrans.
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

  /// Nombre de lectures réelles effectuées (diagnostic et contre-épreuves).
  ///
  /// ★ C'est cette valeur qui permet de démontrer qu'un second consommateur
  ///   NE relit PAS : elle n'augmente pas quand le cache sert.
  int lecturesReelles = 0;

  /// Nombre de services rendus depuis le cache.
  int servicesDepuisCache = 0;

  @visibleForTesting
  int get tailleCache => _cache.length;

  @visibleForTesting
  bool aUneEntree(String cleIdentite) => _cache.containsKey(cleIdentite);

  /// Fabrique du service : `null` ⇒ dépôt de production.
  ProjectionPronosticsService? _serviceForce;

  /// Force le service (tests, et uniquement les tests).
  @visibleForTesting
  set servicePourTest(ProjectionPronosticsService? s) => _serviceForce = s;

  /// Oublie TOUTES les entrées. Appelé par le reset et la restauration.
  ///
  /// ⚠️ N'efface aucune donnée persistée : seuls des objets en mémoire.
  void invaliderTout() {
    _cache.clear();
    if (kDebugMode) {
      debugPrint('[SourceProjections] cache vidé (reset ou restauration)');
    }
  }

  /// Oublie UNE course (une nouvelle projection vient d'être publiée).
  void invalider(String cleIdentite) => _cache.remove(cleIdentite);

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

    // ── 4. La lecture réelle, à la profondeur DEMANDÉE.
    final ProjectionPronosticsService service =
        _serviceForce ?? ProjectionPronosticsService(depot: depot);
    final int profondeur = nombreAffiche > 0 ? nombreAffiche : 1;
    try {
      lecturesReelles++;
      final ProjectionPronostics p = await service.projeter(
        cleIdentite: cle,
        nombreAffiche: profondeur,
      );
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
      _cache.remove(cle);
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
