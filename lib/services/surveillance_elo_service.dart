// ══════════════════════════════════════════════════════════════════════════
// R21 §ELO — SURVEILLANCE DYNAMIQUE DES CHEVAUX EN PROGRESSION ELO.
//
// RÔLE UNIQUE
//   Tenir une liste PERSISTANTE des chevaux qui satisfont les trois critères
//   ELO existants, et la faire évoluer STRICTEMENT d'après les données ELO
//   réelles. Ce service ne calcule aucun ELO : il lit ce que `EloService`
//   porte déjà, et applique la règle de `surveillance_elo_criteres.dart`.
//
// SOURCE UNIQUE (§10 de la consigne)
//   • Les critères : `CriteresProgressionElo` — un seul endroit.
//   • Les valeurs : `EloService` — jamais recalculées, jamais recopiées.
//   • La liste : `surveillance_elo_v1` — une seule clé persistée.
//   La notification et l'indicateur visuel LISENT cette liste ; ils ne la
//   recalculent pas. Il n'existe donc pas trois mécanismes concurrents.
//
// CE QUE CE SERVICE NE FAIT PAS
//   • aucun calcul ELO, aucune formule, aucun K-factor (interdiction §13) ;
//   • aucune acquisition réseau, aucun téléchargement de programme ;
//   • aucun bonus de classement, aucune influence sur les pronostics ;
//   • aucune durée de conservation, aucun plafond, aucune purge ;
//   • le retrait de la liste ne supprime AUCUNE donnée ELO, AUCUN historique,
//     AUCUN résultat, AUCUNE donnée d'apprentissage.
//
// IDENTIFICATION (§6)
//   La clé ELO est `NOM_NORMALISÉ|DISCIPLINE` — c'est l'identité que le
//   système utilise DÉJÀ pour séparer les ratings. On la réutilise telle
//   quelle, sans inventer d'autre identité.
//   `idFournisseur` est mémorisé quand il est connu : il permet un rapprochement
//   FIABLE avec les partants, prioritaire sur le nom (§6 : « ne pas effectuer
//   une association sur le seul nom lorsque l'identité est incertaine »).
//   Aucune fusion de chevaux n'est jamais décidée ici.
// ══════════════════════════════════════════════════════════════════════════

import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'surveillance_elo_criteres.dart';
// ★ R21 tour 4 — barrière de reset RÉUTILISÉE, pas recréée.
//
//   Cette importation crée un CYCLE (`data_refresh_service` →
//   `surveillance_elo_coordination` → `surveillance_elo_service` → ici →
//   `data_refresh_service`). Dart l'autorise : les deux côtés s'atteignent
//   par des singletons `static final` initialisés PARESSEUSEMENT au premier
//   accès, donc aucun ordre d'initialisation n'est requis. Vérifié par
//   `flutter analyze` et par la suite de tests, pas par supposition.
import 'data_refresh_service.dart';

/// Un cheval surveillé, tel qu'il est PERSISTÉ.
///
/// Contient l'identité ELO, les valeurs observées au moment de la mise à jour,
/// et les informations temporelles nécessaires à l'actualisation.
@immutable
class ChevalSurveille {
  const ChevalSurveille({
    required this.cle,
    required this.nom,
    required this.discipline,
    required this.rating,
    required this.progressionMois,
    required this.nbCourses,
    required this.idFournisseur,
    required this.premiereEntree,
    required this.derniereActualisation,
  });

  /// Clé ELO réelle : `NOM_NORMALISÉ|DISCIPLINE`. C'est l'identité de référence.
  final String cle;

  final String nom;
  final String discipline;

  /// Valeurs ELO observées lors de la dernière actualisation. Ce sont des
  /// COPIES de ce que `EloService` portait — jamais des valeurs recalculées.
  final double rating;
  final double progressionMois;
  final int nbCourses;

  /// Identifiant fournisseur, vide si inconnu. Jamais deviné.
  final String idFournisseur;

  /// Horodatages d'observation (informations temporelles du §3).
  final String premiereEntree;
  final String derniereActualisation;

  EtatEloCheval get etat => EtatEloCheval(
        nom: nom,
        discipline: discipline,
        rating: rating,
        progressionMois: progressionMois,
        nbCourses: nbCourses,
        idFournisseur: idFournisseur,
      );

  Map<String, dynamic> toJson() => <String, dynamic>{
        'cle': cle,
        'nom': nom,
        'disc': discipline,
        'rating': rating,
        'var': progressionMois,
        'nb': nbCourses,
        'idf': idFournisseur,
        'entree': premiereEntree,
        'maj': derniereActualisation,
      };

  /// Lecture TOLÉRANTE : une entrée illisible rend `null` et est écartée SEULE.
  static ChevalSurveille? depuisJson(Object? brut) {
    if (brut is! Map) return null;
    final Object? cle = brut['cle'];
    if (cle is! String || cle.isEmpty) return null;
    double d(Object? v) => v is num ? v.toDouble() : 0.0;
    int i(Object? v) => v is num ? v.toInt() : 0;
    String s(Object? v) => v is String ? v : '';
    return ChevalSurveille(
      cle: cle,
      nom: s(brut['nom']),
      discipline: s(brut['disc']),
      rating: d(brut['rating']),
      progressionMois: d(brut['var']),
      nbCourses: i(brut['nb']),
      idFournisseur: s(brut['idf']),
      premiereEntree: s(brut['entree']),
      derniereActualisation: s(brut['maj']),
    );
  }
}

/// Résultat d'une actualisation de la surveillance, rendu pour le diagnostic
/// et les tests. Aucune issue n'est muette.
class BilanSurveillance {
  BilanSurveillance();

  int ajoutes = 0;
  int actualises = 0;
  int retires = 0;
  int inchanges = 0;
  int illisibles = 0;

  /// Clés effectivement entrées dans la surveillance (pour la notification).
  final List<String> clesAjoutees = <String>[];
  /// Clés sorties de la surveillance (l'indicateur visuel doit disparaître).
  final List<String> clesRetirees = <String>[];

  bool get ecritureNecessaire => ajoutes + actualises + retires > 0;

  @override
  String toString() => 'BilanSurveillance(ajout=$ajoutes, maj=$actualises, '
      'retrait=$retires, inchangé=$inchanges, illisible=$illisibles)';
}

class SurveillanceEloService {
  SurveillanceEloService._();
  static final SurveillanceEloService instance = SurveillanceEloService._();

  /// CLÉ LOGIQUE persistée. `shared_preferences` ajoute `flutter.` →
  /// physique `flutter.surveillance_elo_v1`. Le nom est choisi pour être
  /// stable et sans collision avec une clé existante (vérifié).
  static const String kCleLogique = 'surveillance_elo_v1';

  /// Version du format, pour une évolution ultérieure sans perte.
  static const int kVersion = 1;

  /// ★ AUDIT 24/12 — CORRECTION n°63/n°64 : LA RAM NE PERD PLUS L'ÉTAT REFUSÉ.
  ///
  ///   ── LA CONSÉQUENCE FONCTIONNELLE MESURÉE ─────────────────────────────
  ///   `_ecrire()` rendait déjà un `bool`, mais les DEUX appelants
  ///   (`reevaluer` et `synchroniserStrictementDepuisElo`) le jetaient. Sur un
  ///   refus du magasin (false, SANS exception) :
  ///     • `charger()` relisait l'ANCIENNE liste sur le disque ;
  ///     • `CoordinationSurveillanceElo.rafraichirCache()` réinjectait donc
  ///       cette ANCIENNE liste dans le cache d'affichage ;
  ///     • l'indicateur de surveillance d'un cheval qui venait d'entrer
  ///       n'apparaissait JAMAIS, et un cheval retiré restait affiché comme
  ///       surveillé — indéfiniment, sans le moindre signal.
  ///
  ///   Un compteur n'aurait rien résolu. Le correctif garde donc l'état
  ///   DEMANDÉ en mémoire (`_listeNonPersistee`) : `charger()` le superpose au
  ///   disque tant que l'écriture n'a pas été confirmée, et chaque tentative
  ///   d'écriture ultérieure réessaie de le poser. La cohérence est rétablie
  ///   vers le HAUT (la RAM la plus récente gagne), jamais vers le bas.
  ///
  ///   ── POURQUOI CE N'EST PAS UNE SECONDE SOURCE DE VÉRITÉ ───────────────
  ///   L'ensemble est vidé dès qu'une écriture est CONFIRMÉE. Il ne survit
  ///   jamais à un `reinitialiser()` ni à une restauration (voir
  ///   `_viderListeNonPersistee`). Aucune règle d'éligibilité n'est touchée.
  Map<String, ChevalSurveille>? _listeNonPersistee;

  /// Vrai si la dernière écriture a été REFUSÉE (RAM plus récente que disque).
  bool get listeNonPersistee => _listeNonPersistee != null;

  /// Nombre d'écritures refusées depuis le démarrage (diagnostic).
  int _nbRefuseesStockage = 0;
  int get nbRefuseesStockage => _nbRefuseesStockage;

  /// Dernière erreur d'écriture observée, ou `null`.
  Object? _derniereErreurEcriture;
  Object? get derniereErreurEcriture => _derniereErreurEcriture;

  /// Abandonne l'état non persisté (reset, restauration, réinitialisation).
  /// Appelé par les chemins qui REMPLACENT légitimement la liste.
  void viderListeNonPersistee() {
    _listeNonPersistee = null;
  }

  /// ★ R01c-B — MARQUEUR DE RELECTURE DU STOCKAGE : NUMÉRO DU DERNIER REFUS
  ///   D'ÉCRITURE, ET BORNE HAUTE DES REFUS DÉJÀ COUVERTS PAR UNE RELECTURE.
  ///
  ///   ── LE DÉFAUT QUE CE MARQUEUR FERME (MESURÉ) ────────────────────────────
  ///   `charger()` appelait `prefs.reload()` INCONDITIONNELLEMENT. Or
  ///   `reload()` (shared_preferences_legacy.dart:227-232) fait `clear()` puis
  ///   `addAll()` d'une PHOTOGRAPHIE du stockage : émis pendant qu'un reset
  ///   efface les clés, il réinstalle dans le cache du greffon un état périmé.
  ///   `BackupService` balaie ensuite `prefs.getKeys()` — qui lit CE cache
  ///   (l.111) — et ne voit donc plus la clé `cache_reunions_*` que le store
  ///   porte encore : la clé survit à un reset pourtant annoncé complet.
  ///   Défaut reproduit par `test/v34_b5c_rdr01c_barriere_test.dart` (R01c-B,
  ///   l.506 : `Actual: ['cache_reunions_24122026']`).
  ///
  ///   ── CE QUE ÇA NE CHANGE PAS ────────────────────────────────────
  ///   Hors refus, le cache du greffon EST le stockage : `_setValue`, `remove`
  ///   et la restauration le mettent à jour dans le même geste que le store, et
  ///   un redémarrage le reconstruit depuis le disque. Aucune actualisation
  ///   nécessaire n'est donc supprimée. Le seul cas où cache ≠ disque est le
  ///   refus d'écriture — et c'est exactement celui que ce marqueur couvre.
  ///
  ///   ── POURQUOI DEUX ENTIERS ET NON UN BOOLÉEN NI UN COMPTEUR DÉCROISSANT ───
  ///   (les deux formes ont été MESURÉES comme fausses)
  ///   • Un BOOLÉEN remis à zéro après `await prefs.reload()` efface un refus
  ///     survenu PENDANT la relecture : le cache est alors pollué par ce refus
  ///     (le greffon écrit le cache AVANT le store, l.178-188) sans qu'aucune
  ///     relecture ne soit plus armée.
  ///   • Un COMPTEUR DÉCROISSANT (`_refusNonRelus -= couverts`) efface lui aussi
  ///     ce refus : `couverts` est lu AVANT le `await`, donc il ignore le refus
  ///     concurrent. MESURÉ (TG93-T4) : après un refus survenu pendant une
  ///     relecture, `2e lecture : getAll +0` — le marqueur était retombé à zéro
  ///     alors que le cache venait d'être pollué.
  ///   ── LA FORME RETENUE ──────────────────────────────────────────
  ///   • `_refusNonRelus` : NUMÉRO du dernier refus. MONOTONE, jamais
  ///     décrémenté — il ne sert que d'identifiant ;
  ///   • `_refusCouverts` : borne haute des refus DÉJÀ couverts.
  ///   Aucun `await` ne sépare la lecture de la borne et sa mise à jour (Dart est
  ///   mono-thread) : un refus arrivé après la borne porte donc un numéro
  ///   SUPÉRIEUR et reste non couvert. Aucun refus n'est jamais effacé
  ///   rétroactivement.
  int _refusNonRelus = 0;

  /// Borne haute des refus déjà couverts par une relecture aboutie.
  int _refusCouverts = 0;

  /// Vrai si une relecture du stockage est DUE (refus non encore couvert).
  bool get relectureRequise => _refusNonRelus > _refusCouverts;

  /// Lit la liste persistée. Rend une map `cle → ChevalSurveille`.
  ///
  /// Lecture TOLÉRANTE : une entrée corrompue est écartée seule et comptée,
  /// elle ne fait pas perdre les autres (§11 : cohérence après restauration).
  Future<Map<String, ChevalSurveille>> charger() async {
    // ★ Un état demandé et non encore confirmé est PLUS RÉCENT que le disque :
    //   le relire écraserait la surveillance que l'utilisateur vient de voir
    //   changer (voir la documentation de `_listeNonPersistee`).
    final Map<String, ChevalSurveille>? enAttente = _listeNonPersistee;
    if (enAttente != null) return Map<String, ChevalSurveille>.of(enAttente);
    final Map<String, ChevalSurveille> out = <String, ChevalSurveille>{};
    try {
      final prefs = await SharedPreferences.getInstance();
      // ★ AUDIT 24/12 — TG86-g (PIÈGE G6-E) : le cache statique du greffon est
      //   mis à jour AVANT le magasin. Après un refus, `getString` rendrait la
      //   valeur REFUSÉE au lieu de ce que porte réellement le disque.
      //   `reload()` relit le stockage : la lecture reflète le DISQUE.
      //
      // ★ R01c-B — CONDITIONNÉ À LA NÉCESSITÉ RÉELLE (voir `_refusNonRelus`) :
      //   hors refus, cache ≡ stockage, donc aucune relecture n'est due — et une
      //   relecture émise sans nécessité est précisément ce qui remettait le
      //   cache dans un état périmé pendant le balayage du reset (R01c-B).
      if (_refusNonRelus > _refusCouverts) {
        final int couverts = _refusNonRelus;
        final DataRefreshService dataRefresh = DataRefreshService.instance;
        int generation = dataRefresh.generationCache;
        bool lisible = false;
        // ★ R01c-B — UNE RELECTURE DÉJÀ ENGAGÉE PENDANT UN RESET NE DOIT PAS
        //   RÉINTRODUIRE UN INSTANTANÉ PÉRIMÉ. `reload()` fait `getAll()` puis
        //   `clear()` + `addAll()` : la photo a été prise AVANT les suppressions
        //   du reset, et c'est elle qui est ensuite réinstallée dans le cache
        //   (l.227-232). On compare donc la GÉNÉRATION de la barrière de reset
        //   existante (DataRefreshService : monotone, incrémentée au début de
        //   tout reset — déjà utilisée par `_ecrire()` de ce service) : si elle
        //   a bougé pendant la relecture, ou si un reset est en cours, le
        //   résultat est JETÉ et la relecture est REJOUÉE sur le stockage
        //   stabilisé. Aucune primitive nouvelle : la barrière est celle du
        //   service déjà importé.
        for (int essai = 0; essai < 4; essai++) {
          try {
            await prefs.reload();
          } catch (e) {
            // Relecture ÉCHOUÉE : le marqueur reste ARMÉ (aucun décompte) et
            // l'échec est DIT. La lecture n'est pas faite sur un cache dont on
            // ne sait rien : même issue que par le passé (liste illisible →
            // vide).
            debugPrint('[SurveillanceElo] ⚠️ relecture du stockage '
                'impossible — marqueur de refus CONSERVÉ : $e');
            return out;
          }
          final int generationApres = dataRefresh.generationCache;
          if (!dataRefresh.resetEnCours && generationApres == generation) {
            lisible = true;
            break;
          }
          generation = generationApres;
        }
        if (!lisible) {
          // Un reset n'a pas laissé le stockage se stabiliser en 4 relectures :
          // on ne rend pas une carte dont on ne peut pas garantir qu'elle
          // reflète le disque. Le marqueur reste ARMÉ (aucun décompte).
          debugPrint('[SurveillanceElo] ⚠️ relecture non stabilisée '
              '(reset en cours) — marqueur de refus CONSERVÉ');
          return out;
        }
        // Les refus COUVERTS sont ceux qui existaient AVANT la relecture
        // (numéro ≤ `couverts`). Un refus arrivé pendant le `await` porte un
        // numéro SUPÉRIEUR : il reste hors de la borne, donc la relecture
        // suivante est due. Aucun refus n'est effacé rétroactivement.
        if (couverts > _refusCouverts) _refusCouverts = couverts;
      }
      final brut = prefs.getString(kCleLogique);
      if (brut == null || brut.isEmpty) return out;
      final Object? decode = json.decode(brut);
      if (decode is! Map) return out;
      final Object? liste = decode['chevaux'];
      if (liste is! List) return out;
      for (final Object? item in liste) {
        final ChevalSurveille? c = ChevalSurveille.depuisJson(item);
        if (c == null) continue;
        out[c.cle] = c;
      }
    } catch (e) {
      // Une liste illisible ne doit JAMAIS faire planter l'application ni
      // faire croire que personne n'est surveillé sans le dire.
      debugPrint('[SurveillanceElo] ⚠️ liste illisible : $e');
    }
    return out;
  }

  /// Écrit la liste. Rend `true` si l'écriture est confirmée par le stockage.
  ///
  /// ★ R21 tour 4 — DÉFAUT CORRIGÉ : cette écriture était HORS de toute
  ///   barrière de reset.
  ///
  ///   MESURE : `surveillance_elo_v1` était écrite directement par
  ///   `prefs.setString(...)`, sans participation au registre d'écritures
  ///   d'un service encadré. Or `detecterDansProgramme` contient ses PROPRES
  ///   `await` (lecture de la liste, réévaluation) : un reset survenant
  ///   pendant l'un d'eux pouvait être suivi, APRÈS la réouverture des
  ///   barrières, d'une écriture de liste issue d'un état ABOLI. La clé
  ///   réapparaissait alors sur un stockage pourtant réinitialisé — même
  ///   famille de défaut que V29-A/V29-B pour `elo_ratings_v2`.
  ///
  ///   CORRECTION SANS NOUVELLE ARCHITECTURE : on réutilise la barrière
  ///   EXISTANTE de `DataRefreshService` (`resetEnCours` + génération
  ///   monotone), qui encadre déjà tout le cycle de rafraîchissement et est
  ///   déjà fermée par `reinitialiserComplet()`. Aucune primitive, aucun
  ///   service, aucun verrou nouveaux.
  ///
  ///   LIMITE HONNÊTE : cette garde couvre les écritures émises DEPUIS un
  ///   cycle de `DataRefreshService`. Une écriture provenant d'un autre
  ///   appelant (réglages ELO de l'interface) n'est couverte que par
  ///   `resetEnCours`, pas par la génération — car cette génération n'est pas
  ///   la sienne. Ce résidu est documenté et non masqué.
  Future<bool> _ecrire(Map<String, ChevalSurveille> chevaux) async {
    try {
      final DataRefreshService dataRefresh = DataRefreshService.instance;
      // Garde 1 — un effacement est en cours : aucune écriture ne naît.
      if (dataRefresh.resetEnCours) {
        debugPrint('[SurveillanceElo] ⏭️ écriture refusée : reset en cours');
        return false;
      }
      final int generation = dataRefresh.generationCache;

      final prefs = await SharedPreferences.getInstance();
      final List<Map<String, dynamic>> liste = chevaux.values
          .map((ChevalSurveille c) => c.toJson())
          .toList();

      // Garde 2 — le `await` ci-dessus a pu laisser un reset s'armer.
      //   C'est exactement le contrôle que `AlertService._ecrireProtege`
      //   applique entre ses deux gardes.
      if (dataRefresh.resetEnCours ||
          generation != dataRefresh.generationCache) {
        debugPrint('[SurveillanceElo] ⏭️ écriture refusée : génération abolie');
        return false;
      }

      final bool ok = await prefs.setString(
        kCleLogique,
        json.encode(<String, dynamic>{
          'v': kVersion,
          'chevaux': liste,
        }),
      );
      if (!ok) {
        _enregistrerRefus(chevaux, 'setString');
        return false;
      }
      // Écriture CONFIRMÉE : la RAM redevient identique au disque.
      _listeNonPersistee = null;
      _derniereErreurEcriture = null;
      return true;
    } catch (e) {
      _enregistrerRefus(chevaux, 'exception');
      debugPrint('[SurveillanceElo] ⚠️ écriture impossible : $e');
      return false;
    }
  }

  /// Mémorise l'état DEMANDÉ quand le magasin le refuse : la surveillance
  /// demandée reste ainsi lisible (cohérence vers le haut) au lieu de
  /// retomber silencieusement sur un disque périmé.
  void _enregistrerRefus(Map<String, ChevalSurveille> chevaux, String cause) {
    _nbRefuseesStockage++;
    _refusNonRelus++;
    _listeNonPersistee = Map<String, ChevalSurveille>.of(chevaux);
    _derniereErreurEcriture = StateError(
        'écriture refusée par le magasin (surveillance ELO, $cause) sur '
        '« $kCleLogique »');
    debugPrint('[SurveillanceElo] ⚠️ $_derniereErreurEcriture');
  }

  /// RÉÉVALUE la surveillance à partir d'états ELO RÉELS.
  ///
  /// C'est le SEUL point d'entrée d'écriture. Il est appelé :
  ///   • après chaque mise à jour ELO d'un cheval (§3) ;
  ///   • après le chargement du programme, pour les chevaux qu'il contient.
  ///
  /// Aucune valeur ELO n'est modifiée : les états fournis sont recopiés tels
  /// quels dans la liste. Si un cheval n'est plus éligible, il est RETIRÉ, et
  /// aucun historique ELO n'est touché.
  ///
  /// @param etats états ELO réels, un par (nom, discipline)
  Future<BilanSurveillance> reevaluer(Iterable<EtatEloCheval> etats) async {
    final Map<String, ChevalSurveille> actuels = await charger();
    final BilanSurveillance bilan = BilanSurveillance();
    final String maintenant = DateTime.now().toIso8601String();

    for (final EtatEloCheval etat in etats) {
      if (etat.nom.trim().isEmpty) continue;
      // La clé reproduit EXACTEMENT celle d'EloService : NOM_NORMALISÉ|DISC.
      final String cle = _cle(etat.nom, etat.discipline);
      final ChevalSurveille? precedent = actuels[cle];

      final ResultatReevaluation res = reevaluerSurveillance(
        etat: etat,
        etaitSurveille: precedent != null,
        etatSurveillePrecedent: precedent?.etat,
      );

      switch (res.issue) {
        case IssueSurveillance.ajoute:
          actuels[cle] = _creer(cle, etat, maintenant,
              entree: maintenant, actualisation: maintenant);
          bilan.ajoutes++;
          bilan.clesAjoutees.add(cle);
          break;
        case IssueSurveillance.actualiseMaintien:
          actuels[cle] = _creer(cle, etat, maintenant,
              entree: precedent!.premiereEntree, actualisation: maintenant);
          bilan.actualises++;
          break;
        case IssueSurveillance.retire:
          actuels.remove(cle);
          bilan.retires++;
          bilan.clesRetirees.add(cle);
          break;
        case IssueSurveillance.inchange:
          bilan.inchanges++;
          break;
        case IssueSurveillance.absent:
          break;
      }
    }

    if (bilan.ecritureNecessaire) {
      await _ecrire(actuels);
    }
    if (kDebugMode && bilan.ecritureNecessaire) {
      debugPrint('[SurveillanceElo] $bilan');
    }
    return bilan;
  }

  /// Réévalue un SEUL cheval. Utilisé après une mise à jour ELO ciblée.
  Future<BilanSurveillance> reevaluerCheval(EtatEloCheval etat) =>
      reevaluer(<EtatEloCheval>[etat]);

  /// Reconstruit la surveillance à partir de la liste complète des ratings ELO
  /// réellement détenus. C'est l'appel de SYNCHRONISATION : il garantit que la
  /// liste reflète les données ELO et jamais l'inverse (§11), y compris après
  /// une restauration où la liste serait plus ancienne que les ratings.
  ///
  /// ⚠️ Ne crée aucun rating, n'en modifie aucun : il ne fait que les LIRE.
  Future<BilanSurveillance> synchroniserDepuisElo(
      Iterable<EtatEloCheval> ratingsReels) async {
    return reevaluer(ratingsReels);
  }

  /// ★ R21 §10.1 — SYNCHRONISATION STRICTE : la liste devient EXACTEMENT
  /// l'ensemble des chevaux éligibles parmi [ratingsReels].
  ///
  /// POURQUOI CETTE MÉTHODE EXISTE, ALORS QUE [reevaluer] SUFFIT AILLEURS
  ///   `reevaluer` ne retire QUE les chevaux qu'on lui PRÉSENTE : « l'absence
  ///   d'un cheval n'est pas une preuve de non-éligibilité » (propriété mesurée
  ///   et voulue pour la détection dans un programme, qui ne contient qu'une
  ///   partie des chevaux). Cette propriété est FAUSSE dès qu'on dispose de la
  ///   liste EXHAUSTIVE des ratings : là, un cheval absent des ratings n'a plus
  ///   aucune donnée ELO, donc plus aucune raison d'être surveillé.
  ///
  /// CE QUE CETTE MÉTHODE GARANTIT (§10.1)
  ///   Après une restauration, une réinitialisation ou un rechargement, la
  ///   liste ne peut plus contenir un cheval dont les données ELO n'existent
  ///   plus ou ne satisfont plus les critères. Elle est donc ENTIÈREMENT
  ///   RECONSTRUCTIBLE depuis `elo_ratings_v2`, ce qui est précisément la
  ///   propriété demandée.
  ///
  /// CE QU'ELLE NE FAIT JAMAIS
  ///   • aucun calcul ELO, aucune écriture dans `EloService` (§9) ;
  ///   • aucune invention de cheval : elle ne peut que CONSERVER ou RETIRER ;
  ///   • aucune règle de rétention : ni durée, ni plafond.
  Future<BilanSurveillance> synchroniserStrictementDepuisElo(
      Iterable<EtatEloCheval> ratingsReels) async {
    final Map<String, ChevalSurveille> actuels = await charger();
    final BilanSurveillance bilan = BilanSurveillance();
    final String maintenant = DateTime.now().toIso8601String();

    // ── 1. Ce que les ratings réels disent, indexé par la clé officielle.
    final Map<String, EtatEloCheval> eligibles = <String, EtatEloCheval>{};
    for (final EtatEloCheval etat in ratingsReels) {
      if (etat.nom.trim().isEmpty) continue;
      if (!etat.estEligible) continue;
      eligibles[_cle(etat.nom, etat.discipline)] = etat;
    }

    // ── 2. Entrées et mises à jour. La date de première entrée est CONSERVÉE
    //       quand le cheval était déjà suivi : aucune donnée d'historique
    //       n'est réinitialisée.
    for (final MapEntry<String, EtatEloCheval> e in eligibles.entries) {
      final ChevalSurveille? precedent = actuels[e.key];
      if (precedent == null) {
        actuels[e.key] = _creer(e.key, e.value, maintenant,
            entree: maintenant, actualisation: maintenant);
        bilan.ajoutes++;
        bilan.clesAjoutees.add(e.key);
      } else if (!precedent.etat.memeEtatQue(e.value) ||
          precedent.idFournisseur != e.value.idFournisseur) {
        actuels[e.key] = _creer(e.key, e.value, maintenant,
            entree: precedent.premiereEntree, actualisation: maintenant);
        bilan.actualises++;
      } else {
        bilan.inchanges++;
      }
    }

    // ── 3. Retraits : tout surveillé dont la clé N'EST PLUS dans les ratings
    //       éligibles disparaît. C'est le point qui manquait à `reevaluer`.
    final List<String> aRetirer = <String>[];
    for (final String cle in actuels.keys) {
      if (!eligibles.containsKey(cle)) aRetirer.add(cle);
    }
    for (final String cle in aRetirer) {
      actuels.remove(cle);
      bilan.retires++;
      bilan.clesRetirees.add(cle);
    }

    if (bilan.ecritureNecessaire) {
      await _ecrire(actuels);
    }
    if (kDebugMode) {
      debugPrint('[SurveillanceElo] synchronisation stricte : $bilan');
    }
    return bilan;
  }

  ChevalSurveille _creer(
    String cle,
    EtatEloCheval etat,
    String maintenant, {
    required String entree,
    required String actualisation,
  }) =>
      ChevalSurveille(
        cle: cle,
        nom: etat.nom,
        discipline: etat.discipline,
        rating: etat.rating,
        progressionMois: etat.progressionMois,
        nbCourses: etat.nbCourses,
        idFournisseur: etat.idFournisseur,
        premiereEntree: entree,
        derniereActualisation: actualisation,
      );

  /// Reproduit EXACTEMENT la clé d'`EloService` (`_cle` → `_cleNom` +
  /// `normaliserDiscipline`). Toute divergence créerait une seconde identité
  /// pour le même cheval : c'est pourquoi la règle est recopiée ici à
  /// l'identique et vérifiée par test.
  static String _cle(String nom, String discipline) =>
      '${nomNormalise(nom)}|${normaliserDiscipline(discipline)}';

  /// = `EloService._cleNom` (l.2967), recopié à l'identique.
  static String nomNormalise(String nom) =>
      nom.trim().toUpperCase().replaceAll(RegExp(r'\s+'), ' ');

  /// = `EloService.normaliserDiscipline` (l.2971), recopié à l'identique.
  static String normaliserDiscipline(String type) {
    final t = type.toLowerCase();
    if (t.contains('attele') || t.contains('attelé') || t.contains('trot a')) {
      return 'TROT_ATTELE';
    }
    if (t.contains('monte') || t.contains('monté') || t.contains('trot m')) {
      return 'TROT_MONTE';
    }
    if (t.contains('haie') || t.contains('haies')) return 'OBSTACLE_HAIE';
    if (t.contains('steeple')) return 'OBSTACLE_STEEPLE';
    if (t.contains('cross')) return 'OBSTACLE_CROSS';
    if (t.contains('plat')) return 'PLAT';
    if (t.contains('trot')) return 'TROT_ATTELE';
    if (t.contains('galop')) return 'PLAT';
    return 'INCONNU';
  }

  /// Le cheval est-il surveillé pour cette discipline ?
  /// Utilisé par l'INDICATEUR VISUEL et par la détection des partants :
  /// une seule source, donc aucune contradiction possible (§10).
  Future<ChevalSurveille?> surveille({
    required String nom,
    required String discipline,
  }) async {
    final Map<String, ChevalSurveille> liste = await charger();
    return liste[_cle(nom, discipline)];
  }

  /// Version synchrone sur une liste déjà chargée — pour ne pas relire le
  /// disque une fois par partant.
  static ChevalSurveille? chercheDans(
    Map<String, ChevalSurveille> liste, {
    required String nom,
    required String discipline,
  }) =>
      liste[_cle(nom, discipline)];

  /// Effacement lié à une réinitialisation explicitement autorisée.
  Future<bool> reinitialiser() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final bool ok = await prefs.remove(kCleLogique);
      if (!ok) {
        _nbRefuseesStockage++;
        _refusNonRelus++;
        _derniereErreurEcriture = StateError(
            'retrait refusé par le magasin (surveillance ELO) sur « $kCleLogique »');
        debugPrint('[SurveillanceElo] ⚠️ $_derniereErreurEcriture');
        return false;
      }
      // Un retrait CONFIRMÉ remplace légitimement la liste : l'état non
      // persisté n'a plus de raison d'être.
      _listeNonPersistee = null;
      _derniereErreurEcriture = null;
      return true;
    } catch (e) {
      _nbRefuseesStockage++;
      _refusNonRelus++;
      _derniereErreurEcriture = e;
      debugPrint('[SurveillanceElo] ⚠️ réinitialisation impossible : $e');
      return false;
    }
  }
}
