// ═══════════════════════════════════════════════════════════════════════════
//  COTE TRACKER SERVICE — v9.92
//
//  Surveille les mouvements de cotes PMU en temps réel dans la fenêtre
//  des 30 minutes avant chaque départ.
//
//  Fonctionnement :
//   • Poll toutes les 3 minutes les cotes des courses imminentes (< 35 min)
//   • Stocke un historique de cotes par partant sur la fenêtre pré-course
//   • Calcule la variation en % depuis le début de la fenêtre
//   • Déclenche une alerte push si variation > 40% en 15 min sur un cheval
//     déjà recommandé par l'IA (convergence IA + argent informé)
//
//  Critère R (18ème critère IA) :
//   • Dans la fenêtre 30 min → score actif basé sur le mouvement réel
//   • Hors fenêtre → score neutre (50) avec mention "données insuffisantes"
// ═══════════════════════════════════════════════════════════════════════════

import '../data/connaissances/_acquisition/acquisition_pmu.dart';
import 'dart:async';
import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import '../models/zt_models.dart';
import '../utils/date_utils.dart' show jjmmaaaaDepuisDateStr; // ★ BLOC 3 / LOT 2 — A05/A47
// ★ R21 §3 — import 'alert_service.dart' retiré : plus aucune alerte de cote.

// ── Snapshot d'une cote à un instant T ──────────────────────────────────────
class SnapshotCote {
  final DateTime horodatage;
  final double   cote;        // Valeur décimale (ex: 4.5)
  const SnapshotCote({required this.horodatage, required this.cote});
}

// ── Résultat du mouvement pour un partant ───────────────────────────────────
class MouvementCote {
  final String numero;
  final String nom;
  final double coteDebut;     // Première cote observée dans la fenêtre
  final double coteCourante;  // Cote la plus récente
  final double variationPct;  // (coteCourante - coteDebut) / coteDebut * 100
  // Négatif = cote baisse (argent qui rentre) — Positif = cote monte (argent qui fuit)
  final DateTime premierSnap;
  final DateTime dernierSnap;
  final int      nbSnapshots;

  const MouvementCote({
    required this.numero,
    required this.nom,
    required this.coteDebut,
    required this.coteCourante,
    required this.variationPct,
    required this.premierSnap,
    required this.dernierSnap,
    required this.nbSnapshots,
  });

  // Catégorie du mouvement pour l'affichage
  String get categorie {
    if (variationPct <= -40) return 'effondrement';  // Cote chute > 40%
    if (variationPct <= -20) return 'forte_baisse';
    if (variationPct <= -10) return 'baisse';
    if (variationPct >=  40) return 'forte_hausse';  // Cote monte > 40%
    if (variationPct >=  20) return 'hausse';
    if (variationPct >=  10) return 'legere_hausse';
    return 'stable';
  }

  // Score IA (0-100) : baisse de cote = bon signal (argent informé)
  double get scoreIA {
    // Effondrement (-40%+) → score très élevé (90)
    // Forte baisse (-20%) → score élevé (75)
    // Baisse (-10%) → score modéré (62)
    // Stable → neutre (50)
    // Hausse (+10%) → signal négatif (38)
    // Forte hausse (+20%) → signal très négatif (25)
    if (variationPct <= -40) return 90.0;
    if (variationPct <= -20) return 75.0;
    if (variationPct <= -10) return 62.0;
    if (variationPct >=  40) return 15.0;
    if (variationPct >=  20) return 28.0;
    if (variationPct >=  10) return 38.0;
    return 50.0;  // Stable
  }

  String get emoji {
    switch (categorie) {
      case 'effondrement':  return '🔥';
      case 'forte_baisse':  return '📉';
      case 'baisse':        return '↘️';
      case 'forte_hausse':  return '📈';
      case 'hausse':        return '↗️';
      case 'legere_hausse': return '↑';
      default:              return '→';
    }
  }

  String get deltaStr {
    final sign = variationPct < 0 ? '' : '+';
    return '$sign${variationPct.toStringAsFixed(0)}%';
  }
}

// ── CoteTrackerService ───────────────────────────────────────────────────────
class CoteTrackerService {
  static final CoteTrackerService _instance = CoteTrackerService._();
  static CoteTrackerService get instance => _instance;
  CoteTrackerService._();

  /// ★ ACQUISITION CANONIQUE — plus d'URL dupliquée : `AcquisitionPmu.base`
  /// est l'unique autorité. Cette constante locale n'est conservée que
  /// comme point d'ancrage lisible ; elle DÉLÈGUE, elle ne redéfinit pas.
  static const String _baseUrl = AcquisitionPmu.base;
  static const String _specialisation = 'specialisation=INTERNET';

  // ── État interne ────────────────────────────────────────────────────────
  // Clé : 'RNCN_DDMMYYYY|numero' → historique de snapshots
  final Map<String, List<SnapshotCote>> _historique = {};
  // Clé : 'RNCN_DDMMYYYY' → derniers mouvements calculés
  final Map<String, List<MouvementCote>> _mouvements = {};

  Timer? _pollTimer;
  bool   _polling = false;

  // Alertes déjà envoyées pour éviter les doublons
  final Set<String> _alertesEnvoyees = {};

  /// ★ B5b — Jeton de génération du cache.
  ///
  /// Incrémenté à chaque vidage (reset complet). Toute opération asynchrone
  /// capture la valeur au moment où elle DÉMARRE (`_fetchEtStockerCotes`)
  /// et abandonne son écriture si le jeton a changé entre-temps : une
  /// requête HTTP déjà en vol ne peut donc plus repeupler un cache qui
  /// vient d'être vidé, ni réécrire les clés supprimées.
  ///
  /// Portée volontairement limitée à l'écriture : les lectures (`_calculerMouvements`
  /// sur `_historique`) et le calcul des mouvements ne sont PAS modifiés.
  int _generationCache = 0;

  /// ★ B5b — Écritures différées en attente (`_sauvegarderMouvements` /
  /// `_syncMouvementsVersPrefs`). Le vidage les attend avant de rendre la
  /// main, sinon une écriture déjà partie pourrait recréer une clé APRÈS
  /// que le reset l'a supprimée.
  final Set<Future<void>> _ecrituresEnCours = <Future<void>>{};

  /// ★ B5b — Nombre total de vidages effectués (observable par les tests).
  int get generationCache => _generationCache;

  /// ★ B5b — Nombre d'écritures différées encore en vol (observable).
  int get nbEcrituresEnCours => _ecrituresEnCours.length;

  // ★ v9.99 : clé SharedPreferences pour persister les derniers mouvements
  static const String _prefsKeyMouvements = 'cote_tracker_mouvements_v1';
  static const String prefsKeyMouvements = _prefsKeyMouvements;

  /// ★ AUDIT 24/12 — CORRECTION n°59/n°60 : DIAGNOSTIC DES REFUS D'ÉCRITURE.
  ///
  ///   `_sauvegarderMouvements()` (clé `cote_tracker_mouvements_v1`) et
  ///   `_syncMouvementsVersPrefs()` (clé `cote_mouvements_live_v1`, lue par le
  ///   Worker Kotlin) jetaient tous deux le booléen rendu par le magasin. Un
  ///   refus (false, SANS exception) laissait donc la RAM croire les mouvements
  ///   persistés : l'écran les affichait, mais au redémarrage (et pour le
  ///   Worker) l'état était PÉRIMÉ — sans aucun signal.
  ///
  ///   Le booléen est désormais collecté sur les deux écritures.
  ///   • `nbRefuseesStockage` / `derniereErreurEcriture` recensent le refus ;
  ///   • `etatPersistanceMouvements` vaut 'ok' ou 'refus:…' (observable) ;
  ///   • AUCUNE suspension : le suivi de cotes reste pleinement fonctionnel en RAM
  ///     (ARB-40, données non critiques) — seul le mensonge sur la persistance
  ///     est levé.
  int _nbRefuseesStockage = 0;
  int get nbRefuseesStockage => _nbRefuseesStockage;

  Object? _derniereErreurEcriture;
  Object? get derniereErreurEcriture => _derniereErreurEcriture;

  String? _etatPersistanceMouvements;
  String? get etatPersistanceMouvements => _etatPersistanceMouvements;

  /// ★ AUDIT 24/12 — CORRECTION DU DÉFAUT DE COHÉRENCE RAM/DISQUE.
  ///
  ///   ── LA CONSÉQUENCE FONCTIONNELLE MESURÉE ────────────────────────────
  ///   `DataRefreshService` appelle `chargerMouvementsPersistes()` à CHAQUE
  ///   cycle de rafraîchissement (data_refresh_service.dart:1020). Cette
  ///   méthode REMPLACE `_mouvements` par le contenu du disque.
  ///
  ///   Donc, après un refus d'écriture (`setString → false`), la RAM porte les
  ///   mouvements FRAIS et le disque les ANCIENS ; le cycle suivant réécrit le
  ///   disque dans la RAM et **les mouvements frais sont perdus** — pas
  ///   seulement non persistés. Un compteur ne suffirait donc pas : il fallait
  ///   empêcher l'écrasement.
  ///
  ///   ── LE CORRECTIF ─────────────────────────────────────────────────────
  ///   `_mouvementsNonPersistes` est posé dès qu'une écriture est refusée et
  ///   levé dès qu'elle réussit. Tant qu'il est vrai, `chargerMouvementsPersistes()`
  ///   NE REMPLACE PAS la RAM (elle est plus récente que le disque) et retente
  ///   l'écriture : la cohérence est rétablie par le haut, jamais par une
  ///   régression vers l'ancien.
  final Set<String> _clesMouvementsNonPersistees = <String>{};

  /// Vrai si la RAM porte des mouvements plus récents que le disque
  /// (au moins une des deux clés n'a pas été confirmée).
  bool get mouvementsNonPersistes => _clesMouvementsNonPersistees.isNotEmpty;

  /// Clés dont la dernière écriture a été REFUSÉE (observable).
  Set<String> get clesMouvementsNonPersistees =>
      Set<String>.unmodifiable(_clesMouvementsNonPersistees);

  void _signalerRefusMouvements(String operation, String cle) {
    _nbRefuseesStockage++;
    _etatPersistanceMouvements = 'refus:$cle';
    _clesMouvementsNonPersistees.add(cle);
    _derniereErreurEcriture = StateError(
        'écriture refusée par le magasin ($operation) sur « $cle »');
    if (kDebugMode) {
      debugPrint('[CoteTracker] ⚠️ $_derniereErreurEcriture');
    }
  }

  // ── Démarrage / arrêt ────────────────────────────────────────────────────
  void demarrer(List<ZtReunion> reunions) {
    // ★ R21 §3 — plus d'injection de callback : la famille « chute de cote »
    //   n'émet plus de notification. Les mouvements restent calculés et
    //   stockés (acquisitions et IA inchangées).

    _pollTimer?.cancel();
    // Poll toutes les 3 minutes
    _pollTimer = Timer.periodic(const Duration(minutes: 3), (_) {
      _pollCotesImminentes(reunions);
    });
    // Premier poll immédiat
    _pollCotesImminentes(reunions);
  }

  // ★ R21 §3 — `_getCotesChuteActuelles()` SUPPRIMÉE : elle n'alimentait
  //   que la notification de chute de cote, elle-même supprimée.


  void arreter() {
    _pollTimer?.cancel();
    _pollTimer = null;
  }

  /// ★ B5b — Vide les caches RAM du suivi de cote après un reset complet.
  ///
  /// Ce que cette méthode fait :
  ///   • jette `_historique`, `_mouvements` et `_alertesEnvoyees` ;
  ///   • incrémente `_generationCache`, ce qui invalide toute opération
  ///     asynchrone déjà démarrée (écriture différée ou chargement) ;
  ///   • attend les écritures différées encore en vol, pour qu'aucune ne
  ///     recrée les clés après leur suppression par le reset.
  ///
  /// Ce qu'elle ne fait PAS (volontairement) :
  ///   • aucun `prefs.remove()` — c'est le rôle de `reinitialiserComplet()` ;
  ///   • ne touche ni au timer, ni à `_polling`, ni à la fenêtre de 35 min ;
  ///   • ne modifie aucun calcul, aucune catégorie, aucun seuil.
  ///   Le suivi reprend normalement au tick suivant, sur des données neuves.
  Future<void> viderCachePourResetComplet() async {
    _generationCache++;
    _historique.clear();
    _mouvements.clear();
    _alertesEnvoyees.clear();
    // ★ Le vidage RAM vaut remise à zéro de l'écart RAM/disque : il n'y a
    //   plus de « mouvements plus récents que le disque » à protéger.
    _clesMouvementsNonPersistees.clear();

    // Attendre les écritures déjà parties : sans cela, une écriture qui a
    // commencé avant le reset pourrait recréer la clé APRÈS sa suppression.
    final enVol = List<Future<void>>.from(_ecrituresEnCours);
    if (enVol.isNotEmpty) {
      try {
        await Future.wait(enVol);
      } catch (_) {
        // Une écriture qui échoue ne doit jamais faire échouer le reset.
      }
    }
    if (kDebugMode) {
      debugPrint('[CoteTracker] 🧹 Caches vidés (reset complet, '
          'génération $_generationCache)');
    }
  }

  void mettreAJourReunions(List<ZtReunion> reunions) {
    _nbMisesAJour++;
    // Relancer le timer avec les nouvelles réunions
    demarrer(reunions);
  }

  /// Compteur de mesures : nombre d'appels réels à [mettreAJourReunions].
  ///
  /// ⚠️ Sert à MESURER si la cascade post-rafraîchissement est conditionnée au
  ///    changement effectif des données, ou si elle s'exécute à chaque cycle
  ///    même quand rien n'a bougé (§2 : « une donnée inchangée ne doit pas
  ///    provoquer inutilement un nouveau traitement »). Compter un appel privé
  ///    mesurerait une intention ; ce compteur mesure un effet observable.
  int _nbMisesAJour = 0;
  int get nbMisesAJourPourMesure => _nbMisesAJour;

  /// Remet le compteur à zéro. Réservé aux tests.
  void reinitialiserCompteurPourTest() => _nbMisesAJour = 0;

  // ★ v9.99 : Charger les mouvements persistés (appelé au démarrage)
  Future<void> chargerMouvementsPersistes() async {
    // ★ CORRECTION DE COHÉRENCE : si une écriture a été REFUSÉE, la RAM porte
    //   des mouvements plus récents que le disque. Remplacer la RAM par le
    //   disque perdrait ces mouvements (DataRefreshService appelle cette
    //   méthode à CHAQUE cycle). On retente donc l'écriture et, en cas de
    //   succès, la RAM redevient identique au disque.
    if (_clesMouvementsNonPersistees.isNotEmpty) {
      await _sauvegarderMouvements();
      await _syncMouvementsVersPrefs();
      if (_clesMouvementsNonPersistees.isNotEmpty) {
        if (kDebugMode) {
          debugPrint('[CoteTracker] ⏭️ Rechargement sauté : la RAM porte des '
              'mouvements non persistés (${clesMouvementsNonPersistees.join(", ")})');
        }
        return;
      }
    }
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_prefsKeyMouvements);
      // ★ B5b : une clé absente ou vide doit VIDER le cache. Avant ce
      //   correctif, la méthode sortait sans rien effacer : les mouvements
      //   encore en RAM survivaient à une suppression du disque. C'est le
      //   chemin exact par lequel un reset complet se faisait annuler au
      //   cycle de rafraîchissement suivant.
      if (raw == null || raw.isEmpty) {
        _mouvements.clear();
        // On ne touche pas à `_historique` : ce sont des snapshots de
        // session, non persistés, et ils ne contiennent aucune donnée que
        // l'utilisateur aurait « supprimée » via le reset.
        return;
      }
      final int generationAuChargement = _generationCache;
      final Map<String, dynamic> data = jsonDecode(raw) as Map<String, dynamic>;
      final now = DateTime.now();
      final Map<String, List<MouvementCote>> reconstruits = {};
      data.forEach((courseKey, listRaw) {
        // ★ TG86-a2 — LE FILTRE DE RESTAURATION PORTE SUR CHAQUE MOUVEMENT, ET
        //   NON PLUS SUR LA DATE DE LA COURSE.
        //
        //   ── DÉFAUT MESURÉ AVANT CE CORRECTIF ───────────────────────────────
        //   L'ancien filtre reconstruisait la date de la COURSE à partir du
        //   suffixe `_ddmmyyyy` de la clé — donc à MINUIT — puis comparait
        //   `now.difference(courseDate).inHours > 6`. Conséquences mesurées :
        //     • la fenêtre réelle était [00:00, 07:00) du lendemain de la course,
        //       et non « 6 h après le mouvement » : un mouvement de 18 h était
        //       écarté à 00 h 01 (6 h de rétention devenaient ~6 h arbitraires) ;
        //     • `inHours` TRONQUE : 6 h 59 valait 6, donc « 6 h » en valait
        //       presque 7 ;
        //     • le rejet portait sur la COURSE ENTIÈRE (`return` dans le
        //       `forEach`) : un seul mouvement périmé faisait perdre TOUS les
        //       mouvements encore admissibles de la même course.
        //
        //   ── L'ANCRE EST `dernierSnap` (arbitrage option A) ──────────────────
        //   `dernierSnap` est l'instant de la DERNIÈRE observation du mouvement :
        //   c'est la date de la donnée elle-même, pas celle du calendrier de la
        //   course. La rétention de 6 h se mesure donc sur l'âge du mouvement.
        //
        //   ── LES TROIS RÈGLES, EXACTES ────────────────────────────────
        //   1. Âge > 6 h ⇒ ÉCARTÉ ; âge ≤ 6 h ⇒ ADMIS. La comparaison est faite sur
        //      des `Duration` EXACTES (`difference`), sans `inHours` : la borne
        //      incluse à 6 h pile est donc respectée à la microseconde.
        //   2. Horodatage INVALIDE (non analysable) ou dans le FUTUR ⇒ NON
        //      ADMISSIBLE. Un `dernierSnap` postérieur à `now` rendrait un âge
        //      négatif, donc « toujours frais » : c'est précisément ce que la
        //      règle interdit.
        //   3. La filtration est INDIVIDUELLE : un mouvement écarté ne fait
        //      plus perdre les autres mouvements de la même course. Une course
        //      dont TOUS les mouvements sont écartés n'apparaît pas (même
        //      comportement qu'avant : pas de clé vide dans la carte).
        //
        //   ── CE QUE ÇA NE CHANGE PAS ─────────────────────────────────────
        //   • durée de rétention (6 h), formules, poids, seuils, TOP3, fenêtres
        //     du critère R (`estDansFenetre`, `scoreCritereR`) : INCHANGÉS ;
        //   • contrôle d'IDENTITÉ de la course : la clé `courseKey` est CONSERVÉE
        //     telle quelle, sans réécriture ni regroupement ;
        //   • contrôle d'ADMISSIBILITÉ TEMPORELLE : c'ÉTAIT le filtre à minuit.
        //     Il est REMPLACÉ par la mesure sur `dernierSnap` ci-dessous — le
        //     conserver en plus reviendrait à garder le défaut (un mouvement de
        //     18 h perdu à 00 h 01, et un mouvement de 04 h gardé jusqu'à 07 h
        //     alors qu'il n'a plus de donnée fraîche) ;
        //   • `nettoyerDonneesPerimees()` (l.768+) : STRICTEMENT INTACTE, y compris
        //     son filtre à minuit. Elle n'a AUCUN appelant en production — sa
        //     divergence avec le présent filtre est documentée ici et non
        //     corrigée, conformément à l'arbitrage.
        try {
          final List<MouvementCote> list = <MouvementCote>[];
          for (final dynamic e in listRaw as List<dynamic>) {
            // ★ L'ENTRÉE ILLISIBLE EST ÉCARTÉE SEULE : la lecture (donc
            //   `DateTime.parse`) est DANS le `try` par mouvement. Si elle
            //   était laissée dans le `try` de la course, un seul horodatage
            //   invalide ferait perdre TOUS les mouvements valides de la même
            //   course — exactement le défaut que l'arbitrage supprime
            //   (« filtration individuelle par mouvement »).
            final MouvementCote m;
            try {
              final j = e as Map<String, dynamic>;
              m = MouvementCote(
                numero:       j['numero'] as String,
                nom:          j['nom'] as String,
                coteDebut:    (j['coteDebut'] as num).toDouble(),
                coteCourante: (j['coteCourante'] as num).toDouble(),
                variationPct: (j['variationPct'] as num).toDouble(),
                premierSnap:  DateTime.parse(j['premierSnap'] as String),
                dernierSnap:  DateTime.parse(j['dernierSnap'] as String),
                nbSnapshots:  (j['nbSnapshots'] as int? ?? 1),
              );
            } catch (_) {
              continue; // entrée illisible : écartée SEULE, rien n'est fabriqué
            }
            if (now.difference(m.dernierSnap) > const Duration(hours: 6)) {
              continue; // périmé : plus de 6 h après la dernière observation
            }
            if (m.dernierSnap.isAfter(now)) {
              continue; // horodatage FUTUR : non admissible
            }
            list.add(m);
          }
          if (list.isNotEmpty) reconstruits[courseKey] = list;
        } catch (_) {
          // La LISTE de la course elle-même est illisible (type inattendu) :
          // la course est écartée, aucun mouvement n'est fabriqué.
        }
      });

      // ★ B5b : on ne remplace le cache que si aucun vidage n'a eu lieu
      //   pendant le `await` ci-dessus. Sinon on laisse le cache vide.
      if (_generationCache != generationAuChargement) {
        if (kDebugMode) {
          debugPrint('[CoteTracker] ⏭️ Rechargement abandonné : '
              'cache vidé entre-temps (génération changée)');
        }
        return;
      }
      _mouvements
        ..clear()
        ..addAll(reconstruits);
      if (kDebugMode) debugPrint('[CoteTracker] ✅ Mouvements restaurés : ${_mouvements.length} course(s)');
    } catch (e) {
      if (kDebugMode) debugPrint('[CoteTracker] ⚠️ Erreur restauration : $e');
    }
  }

  // ★ v9.99 : Sauvegarder les mouvements actuels dans SharedPreferences
  Future<void> _sauvegarderMouvements() async {
    final int generation = _generationCache;
    final Future<void> travail = () async {
      try {
        final prefs = await SharedPreferences.getInstance();
        // ★ B5b : si un vidage a eu lieu pendant le `await`, on abandonne
        //   AVANT d'écrire — la clé vient d'être supprimée, il ne faut pas
        //   la recréer. C'est la protection contre l'écriture tardive.
        if (_generationCache != generation) return;
        final Map<String, dynamic> data = {};
        _mouvements.forEach((courseKey, mouvs) {
          data[courseKey] = mouvs.map((m) => {
            'numero':       m.numero,
            'nom':          m.nom,
            'coteDebut':    m.coteDebut,
            'coteCourante': m.coteCourante,
            'variationPct': m.variationPct,
            'premierSnap':  m.premierSnap.toIso8601String(),
            'dernierSnap':  m.dernierSnap.toIso8601String(),
            'nbSnapshots':  m.nbSnapshots,
          }).toList();
        });
        final bool ok =
            await prefs.setString(_prefsKeyMouvements, jsonEncode(data));
        if (!ok) {
          _signalerRefusMouvements(
              '_sauvegarderMouvements', _prefsKeyMouvements);
          return;
        }
        _clesMouvementsNonPersistees.remove(_prefsKeyMouvements);
        if (_clesMouvementsNonPersistees.isEmpty) {
          _etatPersistanceMouvements = 'ok';
          _derniereErreurEcriture = null;
        }
      } catch (e) {
        if (kDebugMode) debugPrint('[CoteTracker] ⚠️ Erreur sauvegarde : $e');
      }
    }();
    _suivreEcriture(travail);
    await travail;
  }

  /// ★ B5b — Enregistre une écriture différée pour que le vidage puisse
  /// l'attendre. Ne change rien au comportement de l'écriture elle-même.
  void _suivreEcriture(Future<void> f) {
    _ecrituresEnCours.add(f);
    f.whenComplete(() => _ecrituresEnCours.remove(f)).ignore();
  }

  // ── Accès aux mouvements pour une course ─────────────────────────────────
  List<MouvementCote> mouvementsPourCourse(String courseKey) =>
      _mouvements[courseKey] ?? [];

  MouvementCote? mouvementPourPartant(String courseKey, String numero) {
    return _mouvements[courseKey]
        ?.where((m) => m.numero == numero)
        .firstOrNull;
  }

  // ── Vérifier si on est dans la fenêtre active (< 30 min avant départ) ─────
  bool estDansFenetre(ZtCourse course) {
    final now    = DateTime.now();
    final depart = course.heureDateTime;
    final diff   = depart.difference(now).inMinutes;
    return diff >= 0 && diff <= 30;
  }

  // ── Score du critère R pour un partant ────────────────────────────────────
  // Retourne null si hors fenêtre (affichage "données insuffisantes")
  double? scoreCritereR(String courseKey, String numero) {
    final m = mouvementPourPartant(courseKey, numero);
    if (m == null) return null;
    return m.scoreIA;
  }

  // ══════════════════════════════════════════════════════════════════════════
  //  ★ CORRECTION BLOC 1 — LES MOUVEMENTS DOIVENT EXISTER DANS L'ISOLATE
  //
  //  DÉFAUT MESURÉ. `data_refresh_service._calculerPronosticsBatch()` tourne
  //  dans un `compute()` : c'est un ISOLATE SÉPARÉ, avec sa PROPRE mémoire.
  //  `CoteTrackerService.instance` y est donc une instance NEUVE dont
  //  `_mouvements` est VIDE. Conséquence : `estDansFenetre()` peut être vrai
  //  (il ne dépend que de l'heure), mais `scoreCritereR()` rend TOUJOURS
  //  `null`, donc `p.scoreMouvementCote = 50.0` — le critère R (poids 0.06)
  //  reste neutralisé sur le chemin de l'isolate, EXACTEMENT comme le critère
  //  ELO avant la correction v10.82 (`elo_service.dart:4260`
  //  `chargerDepuisMapIsolate`, documentée au même endroit).
  //
  //  C'est le QUATRIÈME maillon de la chaîne du critère R : ancre (BL3-A22),
  //  consommateur non appelé, producteur qui n'écrit rien, et maintenant
  //  ABSENCE DE LA DONNÉE DANS L'ISOLATE. Le corriger exige de TRANSPORTER les
  //  mouvements calculés dans le processus principal vers l'isolate.
  //
  //  ⚠️ AUCUNE FORMULE N'EST TOUCHÉE : `MouvementCote.scoreIA`, son barème et
  //     `mouvCote: 0.06` sont lus tels quels. Seule la DONNÉE devient
  //     disponible. La sérialisation ci-dessous est purement additive.
  //
  //  ⚠️ PORTÉE VOLONTAIREMENT LIMITÉE À LA FENÊTRE ACTIVE : on n'exporte que
  //     les courses pour lesquelles le suivi est en cours. Les mouvements sont
  //     de toute façon supprimés au-delà de 6 h par `nettoyerDonneesPerimees`
  //     et la fenêtre du critère R est de 30 min.
  // ══════════════════════════════════════════════════════════════════════════

  /// Sérialise les mouvements de cotes courants pour transport inter-isolate.
  ///
  /// Format : `{ courseKey: [ {numero, nom, coteDebut, coteCourante,
  ///             variationPct, premierSnap(ms), dernierSnap(ms), nbSnapshots} ] }`
  ///
  /// Lecture seule : ne modifie ni `_mouvements`, ni `_historique`, ni
  /// `_alertesEnvoyees`. Aucune écriture disque, aucun effet de bord.
  Map<String, dynamic> exporterMouvementsPourIsolate() {
    final Map<String, dynamic> out = <String, dynamic>{};
    _mouvements.forEach((courseKey, mouvements) {
      if (mouvements.isEmpty) return;
      out[courseKey] = mouvements
          .map((m) => <String, dynamic>{
                'numero': m.numero,
                'nom': m.nom,
                'coteDebut': m.coteDebut,
                'coteCourante': m.coteCourante,
                'variationPct': m.variationPct,
                'premierSnap': m.premierSnap.millisecondsSinceEpoch,
                'dernierSnap': m.dernierSnap.millisecondsSinceEpoch,
                'nbSnapshots': m.nbSnapshots,
              })
          .toList();
    });
    return out;
  }

  /// Restaure les mouvements DANS L'ISOLATE, depuis la map produite par
  /// [exporterMouvementsPourIsolate].
  ///
  /// ⚠️ N'ÉCRASE RIEN QUE L'ISOLATE AURAIT CALCULÉ LUI-MÊME : la map est
  ///    ajoutée aux clés existantes. Dans l'isolate, `_mouvements` est vide au
  ///    départ, donc le résultat est exactement la map transmise.
  ///
  /// ⚠️ `scoreIA` n'est PAS transmis : c'est un getter calculé à partir de
  ///    `variationPct` par le barème existant. Transmettre une valeur calculée
  ///    reviendrait à figer un résultat au lieu de le recalculer — on transmet
  ///    donc les ENTRÉES (les variations), jamais la sortie.
  void chargerMouvementsDepuisMapIsolate(Map<String, dynamic> data) {
    int nb = 0;
    data.forEach((courseKey, val) {
      if (val is! List) return;
      final List<MouvementCote> liste = <MouvementCote>[];
      for (final item in val) {
        if (item is! Map) continue;
        try {
          final Map<String, dynamic> m = item.cast<String, dynamic>();
          liste.add(MouvementCote(
            numero: (m['numero'] as String?) ?? '',
            nom: (m['nom'] as String?) ?? '',
            coteDebut: (m['coteDebut'] as num?)?.toDouble() ?? 0.0,
            coteCourante: (m['coteCourante'] as num?)?.toDouble() ?? 0.0,
            variationPct: (m['variationPct'] as num?)?.toDouble() ?? 0.0,
            premierSnap: DateTime.fromMillisecondsSinceEpoch(
                (m['premierSnap'] as num?)?.toInt() ?? 0),
            dernierSnap: DateTime.fromMillisecondsSinceEpoch(
                (m['dernierSnap'] as num?)?.toInt() ?? 0),
            nbSnapshots: (m['nbSnapshots'] as num?)?.toInt() ?? 0,
          ));
        } catch (_) {
          // Une entrée illisible ne doit pas annuler l'import des autres.
        }
      }
      if (liste.isNotEmpty) {
        final List<MouvementCote> cible =
            _mouvements.putIfAbsent(courseKey, () => <MouvementCote>[]);
        cible.addAll(liste);
        nb += liste.length;
      }
    });
    if (kDebugMode) {
      debugPrint('[CoteTracker/isolate] ✅ $nb mouvements restaurés');
    }
  }

  // ── Poll des cotes pour les courses imminentes ────────────────────────────
  Future<void> _pollCotesImminentes(List<ZtReunion> reunions) async {
    if (_polling) return;
    _polling = true;
    try {
      final now = DateTime.now();
      for (final reunion in reunions) {
        final numRMatch = RegExp(r'R(\d+)').firstMatch(reunion.code);
        if (numRMatch == null) continue;
        final numR = int.tryParse(numRMatch.group(1) ?? '') ?? 0;

        for (final course in reunion.courses) {
          final depart = course.heureDateTime;
          final diffMin = depart.difference(now).inMinutes;

          // Fenêtre active : entre 0 et 35 minutes avant le départ
          // (5 min de marge pour s'assurer d'avoir au moins 2 snapshots)
          if (diffMin < 0 || diffMin > 35) continue;

          // ★ BLOC 3 / LOT 2 — MANDAT CORRECTIF (§3, 4ᵉ passe) : LA CLÉ
          //   D'IDENTITÉ VIENT DU JOUR DU PROGRAMME — jamais de `now`.
          //   AVANT : repli sur la date DU JOUR quand `reunion.dateStr` est
          //   vide. Le mouvement de cote d'une course d'hier (ou de demain)
          //   était donc rangé sous la clé d'AUJOURD'HUI, et contaminé la
          //   course de mêmes numéros du jour présent.
          //   Ordre : `reunion.dateStr` → jour du programme de la course →
          //   rien. Aucune date n'est inventée.
          String dateStr = reunion.dateStr.isNotEmpty ? reunion.dateStr : '';
          if (dateStr.isEmpty) dateStr = course.dateStr;
          dateStr = jjmmaaaaDepuisDateStr(dateStr) ?? '';
          if (dateStr.isEmpty) {
            if (kDebugMode) {
              debugPrint('[CoteTracker] R$numR/C${course.numCourse} : jour de '
                  'programme non établi — aucun mouvement enregistré');
            }
            continue;
          }

          final courseKey = 'R${numR}C${course.numCourse}_$dateStr';

          await _fetchEtStockerCotes(
            dateStr:   dateStr,
            numR:      numR,
            numC:      course.numCourse,
            courseKey: courseKey,
            partants:  course.partants,
            course:    course,
          );
        }
      }
    } catch (e) {
      if (kDebugMode) debugPrint('[CoteTracker] Erreur poll: $e');
    } finally {
      _polling = false;
    }
  }

  // ── Fetch les cotes depuis l'API PMU et stocke les snapshots ─────────────
  Future<void> _fetchEtStockerCotes({
    required String       dateStr,
    required int          numR,
    required int          numC,
    required String       courseKey,
    required List<ZtPartant> partants,
    required ZtCourse     course,
  }) async {
    try {
      final url = '$_baseUrl/programme/$dateStr/R$numR/C$numC'
          '/participants?$_specialisation';
      final resp = await http.get(Uri.parse(url), headers: {
        'Accept': 'application/json',
      }).timeout(const Duration(seconds: 8));

      if (resp.statusCode != 200) return;
      final data = jsonDecode(resp.body) as Map<String, dynamic>;
      final list = (data['participants'] as List<dynamic>? ?? []);

      final now = DateTime.now();

      for (final item in list) {
        final numStr = (item['numPmu'] ?? item['numero'])?.toString() ?? '';
        if (numStr.isEmpty) continue;

        // Chercher la cote dans la réponse API
        double cote = 0.0;
        final rapports = item['rapports'] as List<dynamic>? ?? [];
        for (final r in rapports) {
          if ((r['typePari'] as String? ?? '').contains('SIMPLE_GAGNANT') ||
              (r['typePari'] as String? ?? '').contains('E_SIMPLE_GAGNANT')) {
            cote = (r['rapport'] as num?)?.toDouble() ?? 0.0;
            break;
          }
        }
        // Fallback : chercher directement dans les champs du partant
        if (cote <= 0) {
          cote = (item['rapportParis'] as num?)?.toDouble() ?? 0.0;
        }
        if (cote <= 0) continue;

        final snapKey = '$courseKey|$numStr';
        _historique.putIfAbsent(snapKey, () => []);
        _historique[snapKey]!.add(SnapshotCote(horodatage: now, cote: cote));

        // Garder max 20 snapshots (= 1h de données à 3 min/snap)
        if (_historique[snapKey]!.length > 20) {
          _historique[snapKey]!.removeAt(0);
        }
      }

      // Recalculer les mouvements pour cette course
      _calculerMouvements(courseKey, partants, course);

    } catch (e) {
      if (kDebugMode) debugPrint('[CoteTracker] Erreur fetch R${numR}C$numC: $e');
    }
  }

  // ── Calcul des mouvements et détection des alertes ────────────────────────
  void _calculerMouvements(
      String courseKey, List<ZtPartant> partants, ZtCourse course) {
    final mouvements = <MouvementCote>[];
    for (final partant in partants) {
      final snapKey  = '$courseKey|${partant.numero}';
      final snaps    = _historique[snapKey] ?? [];
      if (snaps.length < 2) continue;

      final coteDebut    = snaps.first.cote;
      final coteCourante = snaps.last.cote;
      final variationPct = (coteCourante - coteDebut) / coteDebut * 100;

      final m = MouvementCote(
        numero:        partant.numero,
        nom:           partant.nom,
        coteDebut:     coteDebut,
        coteCourante:  coteCourante,
        variationPct:  variationPct,
        premierSnap:   snaps.first.horodatage,
        dernierSnap:   snaps.last.horodatage,
        nbSnapshots:   snaps.length,
      );
      mouvements.add(m);

      // ★ R21 §3 — la famille « convergence IA + cote » est SUPPRIMÉE.
      //   Le MOUVEMENT reste calculé, conservé et synchronisé : il continue
      //   d'alimenter l'application et l'IA.
    }

    _mouvements[courseKey] = mouvements;
    // ★ v9.93 : Synchroniser les mouvements vers SharedPreferences.
    //   ⚠️ TG86-d (audit 23/12) — DONNEE TRANSMISE AU WORKER KOTLIN VERIFIEE :
    //      `HippiqueWorker.kt` NE LIT PAS `cote_mouvements_live_v1`
    //      (recherche dans android/ : deux commentaires seulement, aucun
    //      lecteur). Il n'existe donc AUCUN consommateur natif de cette cle.
    //      La synchronisation est conservee (comportement inchange, elle sert
    //      d'instantané lisible et de compatibilite ascendante) mais la
    //      mention « pour le Worker Kotlin » etait INEXACTE.
    _syncMouvementsVersPrefs().ignore();
    if (kDebugMode && mouvements.isNotEmpty) {
      debugPrint('[CoteTracker] $courseKey — ${mouvements.length} mouvements calculés');
    }
    // ★ v9.99 : persister après chaque calcul
    _sauvegarderMouvements();
  }

  // ★ v9.93 POINT 4 : Synchroniser les mouvements de cotes vers SharedPreferences.
  //
  // ⚠️ TG86-d (audit 23/12) — VERIFICATION MESUREE : cette cle n'est lue par
  //    AUCUN code natif (`HippiqueWorker.kt` ne la reference pas ; aucun autre
  //    fichier de android/ ne la lit). Le commentaire d'origine « pour que le
  //    Worker Kotlin puisse les lire » est donc FAUX et est corrige ici.
  //    L'ecriture est conservee : elle n'est pas nuisible et reste un instantane
  //    exploitable (sauvegarde/export) ; seul le motif annonce change.
  // Format JSON : [{'courseKey': '...', 'numero': '...', 'nomCheval': '...',
  //                'coteDebut': 0.0, 'coteCourante': 0.0, 'variationPct': 0.0,
  //                'scoreIA': 0.0, 'categorie': '...'}]
  Future<void> _syncMouvementsVersPrefs() async {
    final int generation = _generationCache;
    final Future<void> travail = () async {
      try {
        final prefs = await SharedPreferences.getInstance();
        // ★ B5b : même protection que _sauvegarderMouvements — ne pas
        //   recréer 'cote_mouvements_live_v1' après un vidage.
        if (_generationCache != generation) return;
        final tous  = <Map<String, dynamic>>[];
        _mouvements.forEach((courseKey, mouvements) {
          for (final m in mouvements) {
            if (m.variationPct.abs() < 5) continue; // ignorer les mouvements insignifiants
            tous.add({
              'courseKey':    courseKey,
              'numero':       m.numero,
              'nomCheval':    m.nom,
              'coteDebut':    m.coteDebut,
              'coteCourante': m.coteCourante,
              'variationPct': m.variationPct,
              'scoreIA':      0.0, // sera rempli par le caller qui a accès à scoreIA
              'categorie':    m.categorie,
            });
          }
        });
        final bool ok =
            await prefs.setString('cote_mouvements_live_v1', json.encode(tous));
        if (!ok) {
          _signalerRefusMouvements(
              '_syncMouvementsVersPrefs', 'cote_mouvements_live_v1');
          return;
        }
        _clesMouvementsNonPersistees.remove('cote_mouvements_live_v1');
        if (_clesMouvementsNonPersistees.isEmpty) {
          _etatPersistanceMouvements = 'ok';
          _derniereErreurEcriture = null;
        }
      } catch (e) {
        if (kDebugMode) debugPrint('[CoteTracker] Erreur sync prefs: $e');
      }
    }();
    _suivreEcriture(travail);
    await travail;
  }
  void nettoyerDonneesPerimees() {
    final now = DateTime.now();
    _historique.removeWhere((key, snaps) {
      if (snaps.isEmpty) return true;
      // Supprimer les données de plus de 3h
      return now.difference(snaps.last.horodatage).inHours > 3;
    });
    _mouvements.removeWhere((key, _) {
      // Extraire la date depuis la clé
      final dateMatch = RegExp(r'_(\d{8})$').firstMatch(key);
      if (dateMatch == null) return false;
      final ds = dateMatch.group(1)!;
      try {
        final d = int.parse(ds.substring(0, 2));
        final m = int.parse(ds.substring(2, 4));
        final y = int.parse(ds.substring(4, 8));
        final courseDate = DateTime(y, m, d);
        return now.difference(courseDate).inHours > 6;
      } catch (_) {
        return false;
      }
    });
  }
}
