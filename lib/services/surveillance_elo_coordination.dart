// ══════════════════════════════════════════════════════════════════════════
// R21 §ELO — COORDINATION DE LA SURVEILLANCE ELO.
//
// RÔLE UNIQUE
//   Faire le lien entre trois choses qui existaient déjà séparément :
//     1. les ratings ELO réels (`EloService`)          → LECTURE seule ;
//     2. la liste persistée des chevaux surveillés      → `SurveillanceEloService` ;
//     3. l'émission des notifications                   → `AlertService`.
//   Ce fichier ne contient AUCUNE règle métier nouvelle : les seuils sont dans
//   `surveillance_elo_criteres.dart`, la persistance dans
//   `surveillance_elo_service.dart`, l'émission dans `AlertService`.
//
// POURQUOI CE FICHIER EXISTE (et pas de la logique recopiée dans chaque écran)
//   La consigne autorise explicitement à réutiliser la même logique de
//   détection « depuis les points d'entrée concernés, sans dupliquer les
//   calculs ni créer une architecture parallèle ». Ce fichier EST ce point de
//   passage unique : `DataRefreshService` (rafraîchissement réseau et
//   arrière-plan), `main.dart` (démarrage), la restauration de sauvegarde et
//   l'écran de course l'appellent tous. Il n'existe donc pas deux détections.
//
// CE QU'IL NE FAIT JAMAIS
//   • aucune requête réseau, aucun téléchargement de programme ;
//   • aucun calcul ELO, aucune écriture dans `EloService` ;
//   • aucune modification des partants, de leur ordre, des pronostics, des
//     sélections IA ou du classement ;
//   • aucune décision de fusion d'identités.
//
// LIMITE TECHNIQUE ASSUMÉE ET DOCUMENTÉE ICI
//   L'identité disponible dans `elo_ratings_v2` est `NOM_NORMALISÉ|DISCIPLINE`.
//   Il n'existe AUCun identifiant plus fort dans les données ELO : ce n'est pas
//   un choix de ma part, c'est la forme réelle de la clé produite par
//   `EloService`. La règle appliquée est donc :
//     • correspondance exigée sur la clé complète (nom ET discipline) ;
//     • si les DEUX identifiants fournisseur sont connus et DIFFÈRENT, la
//       correspondance est REFUSÉE et comptée (`refusesIdentiteDivergente`) —
//       on ne rapproche jamais deux identités qui se contredisent ;
//     • si l'un des deux identifiants est inconnu, la clé nom+discipline fait
//       foi, comme partout ailleurs dans le système ELO.
// ══════════════════════════════════════════════════════════════════════════

import 'package:flutter/foundation.dart';

import '../models/zt_models.dart';
import 'alert_service.dart';
import 'elo_service.dart';
import 'surveillance_elo_criteres.dart';
import 'surveillance_elo_service.dart';

/// Résultat d'un cycle de coordination. Aucune issue n'est muette : chaque
/// valeur est un COMPTAGE de ce qui s'est réellement passé, jamais une
/// estimation.
class RepercussionSurveillanceElo {
  RepercussionSurveillanceElo({required this.bilan});

  /// Bilan de l'actualisation de la liste persistée (entrées, retraits, …).
  final BilanSurveillance bilan;

  /// Chevaux surveillés effectivement retrouvés parmi les partants.
  int correspondancesTrouvees = 0;

  /// Notifications effectivement soumises à `AlertService` (donc ayant franchi
  /// ses portes : réglage, périmètre, déduplication, reset).
  /// ⚠️ Ce n'est PAS une preuve d'affichage système : c'est un compte d'appels
  ///    acceptés par le service.
  int notificationsEmises = 0;

  /// Partants ignorés parce que non partants (`statutPmu != 'PARTANT'`).
  int nonPartantsIgnores = 0;

  /// Courses ignorées parce que déjà passées (heure de départ révolue).
  int coursesPasseesIgnorees = 0;

  /// Correspondances refusées par divergence des identifiants fournisseur.
  int refusesIdentiteDivergente = 0;

  /// Partants sans nom exploitable (identité absente).
  int sansNom = 0;

  /// Vrai si la liste persistée a été modifiée par ce cycle.
  bool get ecritureNecessaire => bilan.ecritureNecessaire;

  @override
  String toString() => 'RepercussionSurveillanceElo($bilan, '
      'correspondances=$correspondancesTrouvees, '
      'notifs=$notificationsEmises, nonPartants=$nonPartantsIgnores, '
      'coursesPassees=$coursesPasseesIgnorees, '
      'identitesDivergentes=$refusesIdentiteDivergente, sansNom=$sansNom)';
}

class CoordinationSurveillanceElo extends ChangeNotifier {
  CoordinationSurveillanceElo._();
  static final CoordinationSurveillanceElo instance =
      CoordinationSurveillanceElo._();

  SurveillanceEloService get _surveillance => SurveillanceEloService.instance;

  // ── Cache en mémoire pour l'affichage synchrone (indicateur visuel) ──────
  //
  // Un widget ne peut pas attendre une lecture disque à chaque partant : le
  // cache est donc tenu à jour par les cycles de coordination, et lu
  // synchronement par l'interface. Le cache n'est JAMAIS la source de vérité :
  // il est rechargé depuis le stockage par [rafraichirCache].
  Map<String, ChevalSurveille> _cache = <String, ChevalSurveille>{};
  bool _cacheCharge = false;

  /// Nombre d'entrées du cache, pour le diagnostic et les tests.
  int get nbCache => _cache.length;
  bool get cacheCharge => _cacheCharge;

  /// Signature du contenu du cache, pour ne notifier QUE sur un changement
  /// réel. Une notification par cycle de 15 minutes, même sans changement,
  /// reconstruirait inutilement toutes les cartes de partants.
  String _signature = '';

  static String _signatureDe(Map<String, ChevalSurveille> m) {
    final List<String> cles = m.keys.toList()..sort();
    return cles
        .map((String k) {
          final ChevalSurveille c = m[k]!;
          return '$k=${c.rating}/${c.progressionMois}/${c.nbCourses}';
        })
        .join(';');
  }

  /// ★ R21 §5 — L'INDICATEUR SE MET À JOUR SANS ROUVRIR LA COURSE.
  ///
  ///   ANOMALIE MESURÉE AVANT CORRECTION : `CoordinationSurveillanceElo`
  ///   n'était qu'un porteur d'état. Le badge lisait le cache au moment du
  ///   `build` de la carte de partant, et `course_detail_screen` n'écoute aucun
  ///   notifier (mesuré : aucun `AnimatedBuilder`, `Consumer`, `addListener`
  ///   ni `StreamBuilder`). Conséquence : un cheval entrant en surveillance
  ///   pendant que l'écran était ouvert ne faisait apparaître l'indicateur
  ///   qu'après un `setState` déclenché par un AUTRE motif, ou après
  ///   fermeture/réouverture de la course. §5 l'interdit explicitement.
  ///
  ///   CORRECTIF : ce service devient un `ChangeNotifier`, et notifie
  ///   UNIQUEMENT quand la signature du cache change réellement. Le badge
  ///   s'abonne (`ListenableBuilder`). Aucune règle métier n'est touchée :
  ///   seul le rafraîchissement de l'affichage change de mécanisme.
  ///
  /// Recharge le cache depuis le stockage persisté. À appeler au démarrage et
  /// après toute modification de la liste (cycle de coordination, restauration).
  Future<void> rafraichirCache() async {
    final Map<String, ChevalSurveille> nouveau = await _surveillance.charger();
    final String nouvelleSignature = _signatureDe(nouveau);
    _cache = nouveau;
    _cacheCharge = true;
    if (nouvelleSignature != _signature) {
      _signature = nouvelleSignature;
      notifyListeners();
    }
  }

  /// Lecture SYNCHRONE pour l'interface : `null` si le cheval n'est pas
  /// surveillé pour cette discipline.
  ///
  /// Si le cache n'a jamais été chargé, rend `null` — un indicateur absent est
  /// une information honnête, alors qu'un indicateur inventé ne le serait pas.
  /// `rafraichirCache()` est appelé au démarrage par `main.dart`.
  ChevalSurveille? indicateurPour({
    required String nom,
    required String discipline,
  }) {
    if (!_cacheCharge) return null;
    return SurveillanceEloService.chercheDans(
      _cache,
      nom: nom,
      discipline: discipline,
    );
  }

  /// Vrai si au moins un cheval est surveillé — permet à l'interface d'éviter
  /// un travail d'affichage inutile quand la liste est vide.
  bool get aDesChevauxSurveilles => _cache.isNotEmpty;

  int get nbChevauxSurveilles => _cache.length;

  // ══════════════════════════════════════════════════════════════════════
  //  1. ACTUALISATION APRÈS ÉVOLUTION ELO (§3)
  //
  //  Lit les ratings RÉELS déjà en mémoire dans `EloService` et les recopie
  //  dans la liste de surveillance. Aucune valeur n'est calculée ni modifiée.
  //
  //  ⚠️ GARDE MESURÉE : `exporterPourBackup()` sérialise `_ratings` EN RAM.
  //     Si le service n'a pas encore chargé son état, la map est VIDE — et une
  //     liste vide ne doit surtout pas être interprétée comme « plus aucun
  //     cheval n'est éligible ». Deux protections :
  //       • `nbChevauxSuivis == 0` ⇒ on ne fait RIEN et on le signale ;
  //       • `reevaluer()` lui-même ne retire que les chevaux qu'on lui
  //         présente : une absence n'est jamais une preuve d'inéligibilité.
  // ══════════════════════════════════════════════════════════════════════
  Future<RepercussionSurveillanceElo> actualiserDepuisElo() async {
    final int nb = EloService.instance.nbChevauxSuivis;
    final BilanSurveillance vide = BilanSurveillance();
    if (nb == 0) {
      if (kDebugMode) {
        debugPrint('[CoordELO] ⏭️ actualisation ignorée : aucun rating ELO en '
            'mémoire (état non chargé) — la liste est laissée INTACTE');
      }
      return RepercussionSurveillanceElo(bilan: vide);
    }

    final Iterable<EtatEloCheval> etats = etatsEloReels();
    final BilanSurveillance bilan = await _surveillance.reevaluer(etats);
    if (bilan.ecritureNecessaire) await rafraichirCache();
    return RepercussionSurveillanceElo(bilan: bilan);
  }

  // ══════════════════════════════════════════════════════════════════════
  //  1bis. RESYNCHRONISATION STRICTE (§10.1)
  //
  //  POURQUOI CE N'EST PAS LE MÊME TRAVAIL QUE `actualiserDepuisElo()`
  //    `reevaluer` ne retire que les chevaux qu'on lui présente : c'est la
  //    bonne règle face à un PROGRAMME, qui ne contient qu'une partie des
  //    chevaux du monde. Face à la liste EXHAUSTIVE des ratings, c'est la
  //    mauvaise règle : un cheval absent des ratings n'a plus aucune donnée
  //    ELO, donc plus aucune raison d'être surveillé.
  //
  //  QUAND CETTE MÉTHODE EST LÉGITIME, ET SEULEMENT ALORS
  //    Après un événement qui a REMPLACÉ l'ensemble des ratings :
  //    restauration de sauvegarde, réinitialisation, rechargement forcé.
  //    C'est pourquoi elle est publique mais nommée explicitement : elle ne
  //    doit pas être appelée sur un cycle de rafraîchissement ordinaire, où
  //    `EloService` pourrait ne pas avoir fini de charger.
  //
  //  ⚠️ GARDE : si `EloService` n'a AUCUN rating en mémoire, on ne peut pas
  //     distinguer « plus aucun cheval éligible » de « état pas encore lu ».
  //     On ne touche donc à rien : vider la liste sur cette ambiguïté serait
  //     détruire une donnée sans preuve.
  // ══════════════════════════════════════════════════════════════════════
  Future<BilanSurveillance> resynchroniserStrictement() async {
    if (EloService.instance.nbChevauxSuivis == 0) {
      if (kDebugMode) {
        debugPrint('[CoordELO] ⏭️ resynchronisation stricte ignorée : aucun '
            'rating ELO chargé — impossible de distinguer « aucun éligible » '
            'de « état non lu ». Liste laissée INTACTE.');
      }
      return BilanSurveillance();
    }
    final BilanSurveillance bilan =
        await _surveillance.synchroniserStrictementDepuisElo(etatsEloReels());
    if (bilan.ecritureNecessaire) await rafraichirCache();
    return bilan;
  }

  /// Convertit les ratings ELO RÉELS en états exploitables.
  ///
  /// Source unique : `EloService.exporterPourBackup()`, qui rend exactement la
  /// forme persistée (`{cle: {'nom','rating','nb','var'}}`). On ne lit aucune
  /// formule : la clé donne nom et discipline, le corps donne les trois
  /// valeurs, telles quelles.
  ///
  /// `nb` = `nbCourses` et `var` = `variationMois` : identité sémantique
  /// prouvée par `EloScore.toJson()` (`zt_models.dart`).
  static Iterable<EtatEloCheval> etatsEloReels() {
    final Map<String, dynamic> data = EloService.instance.exporterPourBackup();
    final List<EtatEloCheval> out = <EtatEloCheval>[];
    data.forEach((String cle, dynamic valeur) {
      if (valeur is! Map) return;
      final String nomDepuisCle = cle.split('|').first;
      final String discDepuisCle =
          cle.contains('|') ? cle.substring(cle.indexOf('|') + 1) : '';
      final Object? nom = valeur['nom'];
      final Object? rating = valeur['rating'];
      final Object? varMois = valeur['var'];
      final Object? nb = valeur['nb'];
      final String nomReel = nom is String && nom.trim().isNotEmpty
          ? nom
          : nomDepuisCle;
      if (nomReel.trim().isEmpty) return;
      out.add(EtatEloCheval(
        nom: nomReel,
        discipline: discDepuisCle,
        rating: rating is num ? rating.toDouble() : 0.0,
        progressionMois: varMois is num ? varMois.toDouble() : 0.0,
        nbCourses: nb is num ? nb.toInt() : 0,
      ));
    });
    return out;
  }

  // ══════════════════════════════════════════════════════════════════════
  //  2. DÉTECTION DANS LE PROGRAMME DÉJÀ TÉLÉCHARGÉ (§2)
  //
  //  ⚠️ AUCUNE ACQUISITION RÉSEAU ICI. La méthode reçoit les réunions déjà
  //     chargées par l'appelant et ne fait que les parcourir. C'est ce qui
  //     respecte « Ne déclenche aucune acquisition réseau supplémentaire » et
  //     « Ne télécharge pas les programmes des jours suivants ».
  // ══════════════════════════════════════════════════════════════════════
  Future<RepercussionSurveillanceElo> detecterDansProgramme(
    List<ZtReunion> reunions, {
    DateTime? instant,
  }) async {
    final DateTime maintenant = instant ?? DateTime.now();
    if (!_cacheCharge) await rafraichirCache();

    final BilanSurveillance vide = BilanSurveillance();
    final RepercussionSurveillanceElo r =
        RepercussionSurveillanceElo(bilan: vide);

    if (_cache.isEmpty) return r;

    final List<EtatEloCheval> etatsRencontres = <EtatEloCheval>[];

    for (final ZtReunion reunion in reunions) {
      final Match? mR = RegExp(r'R(\d+)').firstMatch(reunion.code);
      final int numR = mR != null ? int.tryParse(mR.group(1) ?? '') ?? 0 : 0;

      for (final ZtCourse course in reunion.courses) {
        // ── Course déjà passée : on ne signale pas une participation qui a
        //    eu lieu ou qui est en cours. Aucune donnée n'est supprimée.
        //    ⚠️ La comparaison n'est faite que si `dateStr` est une date
        //    COMPLÈTE (8 chiffres) : `heureDateTime` rend un repère lointain
        //    quand la date manque, ce qui ferait passer une course future pour
        //    passée. On ne conclut donc rien dans ce cas.
        DateTime? heureDepart;
        if (course.dateStr.length == 8) {
          final DateTime hd = course.heureDateTime;
          heureDepart = hd;
          if (hd.isBefore(maintenant)) {
            r.coursesPasseesIgnorees++;
            continue;
          }
        }

        for (final ZtPartant partant in course.partants) {
          // ── Non-partant : jamais signalé (§7 : « les non-partants »).
          if (partant.statutPmu != 'PARTANT') {
            r.nonPartantsIgnores++;
            continue;
          }
          if (partant.nom.trim().isEmpty) {
            r.sansNom++;
            continue;
          }

          final ChevalSurveille? surveille =
              SurveillanceEloService.chercheDans(
            _cache,
            nom: partant.nom,
            discipline: course.type,
          );
          if (surveille == null) continue;

          // ── Identités fournisseur contradictoires ⇒ refus explicite.
          if (surveille.idFournisseur.isNotEmpty &&
              partant.idFournisseur.isNotEmpty &&
              surveille.idFournisseur != partant.idFournisseur) {
            r.refusesIdentiteDivergente++;
            if (kDebugMode) {
              debugPrint('[CoordELO] ⛔ identité divergente pour '
                  '"${partant.nom}" : ELO=${surveille.idFournisseur}, '
                  'programme=${partant.idFournisseur}');
            }
            continue;
          }

          r.correspondancesTrouvees++;
          etatsRencontres.add(surveille.etat);

          final bool soumise = AlertService.instance.signalerProgressionElo(
            cheval: surveille,
            nomCourse: course.nom,
            hippodrome: reunion.lieu,
            dateStr: course.dateStr.isNotEmpty
                ? course.dateStr
                : reunion.dateStr,
            numReunion: numR,
            numCourse: course.numCourse,
            heureDepart: heureDepart,
          );
          if (soumise) r.notificationsEmises++;
        }
      }
    }

    // ── La liste est réactualisée avec les états RENCONTRÉS : c'est la même
    //    source que la notification et l'indicateur, donc aucune contradiction
    //    possible entre les trois (§10). Les chevaux non rencontrés ne sont pas
    //    touchés : leur absence du programme du jour n'est pas une preuve.
    if (etatsRencontres.isNotEmpty) {
      final BilanSurveillance bilan =
          await _surveillance.reevaluer(etatsRencontres);
      if (bilan.ecritureNecessaire) await rafraichirCache();
    }

    if (kDebugMode && r.correspondancesTrouvees > 0) {
      debugPrint('[CoordELO] $r');
    }
    return r;
  }
}
