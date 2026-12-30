// ═══════════════════════════════════════════════════════════════════
//  HOME SCREEN — v10.68
//  PMU IA : courses à jour + conseil IA + meilleur pari
//  ★ v10.68 : Présence IA 🧠 — glow breathing + bottom sheet premium
//             Référence moteur narratif V3 via IaNarrativeMemoryService
// ═══════════════════════════════════════════════════════════════════
import 'dart:async';

import 'package:flutter/material.dart';
import '../widgets/favori_button.dart';
import 'package:provider/provider.dart';
import '../models/zt_models.dart';
import '../services/data_refresh_service.dart';
// ★ BLOC 3 / LOT 3 — A04 : l'issue du chargement est un ÉTAT TYPÉ
//   (`aucuneCourse` = la source a confirmé une journée vide ; `null` /
//   `inconnue` = AUCUNE tentative n'a encore eu lieu). L'accueil s'en sert
//   pour ne jamais annoncer une absence de course sans information.
import '../services/zone_turf_service.dart' show IssueChargement;
import '../services/ia_personality_service.dart';  // ★ v9.85
import '../services/ia_memory_service.dart';       // ★ v9.89
import '../services/ia_memory_models.dart' show PremiumPronosticDuJour, SelectionWidgetPremiumDuJour; // ★ v10.37/v10.62
import '../widgets/ia/ia_bubble_widget.dart';       // ★ v9.85
import '../widgets/ia/ia_speech_widget.dart';       // ★ v9.85
import '../widgets/arrivee_reelle_widget.dart';
import 'course_detail_screen.dart';
import 'fiche_cheval_screen.dart';
import 'ia_journal_screen.dart';                // ★ v9.89
import '../services/alert_service.dart';         // ★ v10.23
import '../main.dart' show NavigationNotifier;   // ★ v10.23
import 'ia_performance_screen.dart';             // ★ v10.27 : raccourci calendrier
import '../utils/premium_utils.dart';            // ★ v10.55 : helpers premium centralisés
// ★ BLOC 3 / LOT 3 — A06 : la catégorie de confiance est une SOURCE UNIQUE
//   (couleur + libellé produits ensemble). Les quatre copies des seuils
//   80/65/50 de cet écran délèguent désormais à `categoriePourMesure`.
//   Aucun seuil n'est modifié.
import '../utils/categorie_confiance.dart';
import '../utils/date_utils.dart' show dateDepuisCourseKey; // ★ A-2 : date réelle de la course
import '../utils/premium_streak_ui.dart';        // ★ v10.61 : phrase série premium commune
import '../services/ia_memory_models.dart' show PremiumStreak; // ★ v10.61
import '../services/ia_narrative_memory_service.dart'; // ★ v10.68 : présence IA accueil
import '../models/ia_narrative_models.dart';           // ★ v10.68 : IaNarrativeContext
import 'package:shared_preferences/shared_preferences.dart'; // ★ v10.68 : lecture pseudo
import '../services/quasi_gros_paris_service.dart'
    show evaluerPariOrdreDesordre; // ★ v10.76 : évaluateur unifié
// ★ BLOC 3 / LOT 3 — A03 : la médaille d'un pari est un ÉTAT TYPÉ
//   (`MedailleResultat`), dérivé par `EvaluationPari.medaille` des seuls états
//   métier (`estGagnant`, `ordreExact`, `estQuasi`). Le badge du Meilleur Pari
//   en tire son texte, sa couleur et son fond — plus aucun `startsWith('✅')`.
import '../models/quasi_gros_paris_models.dart' show MedailleResultat;
// ★ CHANTIER 56 / LOT 3 / É9 — les deux pronostics, format compact. Raccordé à
//   la SOURCE COMMUNE validée en brique 1 : aucun recalcul local.
import '../widgets/ia/ligne_double_compacte.dart';


class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  /// ★ MANDAT 23/12 — HORLOGE DU FILTRAGE DES PROCHAINES COURSES.
  ///
  /// `null` en production ⇒ `DateTime.now`. Un test peut la fixer pour PROUVER,
  /// sur le parcours réel, qu'une course de 12 h est retenue à 11 h 30 et
  /// écartée à 12 h 31 — sans dépendre de l'heure à laquelle le test s'exécute.
  ///
  /// Même idiome que `IaPerformanceScreen.horlogeAnalyseJournee` (horloge
  /// injectée, `null` ⇒ horloge réelle) et que
  /// `DataRefreshService.injecterHorlogeCloturePourTest`.
  ///
  /// Portée STRICTEMENT bornée : cette horloge ne sert QU'À la comparaison
  /// `heureDateTime.isAfter(now − 30 min)` de `_prochainesCourses`. Elle ne
  /// touche ni la règle des 30 minutes elle-même, ni les heures de départ, ni
  /// le T−10, ni les dates PMU, ni l'IA, ni les alertes.
  @visibleForTesting
  static DateTime Function()? horlogeProchainesCourses;

  /// Référence d'instant effective pour le filtrage : injectée en test, réelle
  /// sinon.
  static DateTime maintenantProchainesCourses() =>
      (horlogeProchainesCourses ?? DateTime.now)();

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  // Les données viennent désormais du DataRefreshService (Provider global)

  // ★ fix #3 : _reunions lit depuis le service sans context.read hors build
  List<ZtReunion> get _reunions =>
      DataRefreshService.instance.reunions;

  // ★ v10.63 : écoute NavigationNotifier pour recalculer le bandeau Conseils IA
  // au retour de la page Conseils (index 1 → index 0).
  int _dernierIndexNav = 0;

  /// Référence gardée du [NavigationNotifier].
  ///
  /// ⚠ CYCLE DE VIE — ne JAMAIS relire le Provider dans `dispose()`.
  /// `dispose()` s'exécute pendant `_InactiveElements._unmountAll()`, quand
  /// l'élément est déjà désactivé : un `context.read<T>()` y lève
  /// « Looking up a deactivated widget's ancestor is unsafe ».
  /// Cette exception interrompt la boucle de démontage
  /// (`framework.dart`, `elements.reversed.forEach(_unmount)`) : les éléments
  /// suivants ne sont JAMAIS démontés, leurs `dispose()` ne s'exécutent pas,
  /// leurs minuteurs périodiques restent pendants et leurs animations restent
  /// enregistrées. La référence est donc capturée dans `initState()`.
  NavigationNotifier? _navNotifier;

  /// Minuteur de la bulle matinale, annulable.
  ///
  /// ⚠ CYCLE DE VIE — `Future.delayed` n'est pas annulable : le rappel restait
  /// enregistré après le démontage de l'écran et se déclenchait sur un arbre
  /// mort (`!mounted` protégeait le corps, pas le minuteur). Un [Timer] que
  /// l'on annule dans `dispose()` supprime la référence pendante.
  ///
  /// ⚠ H1 — AUCUN `Completer`, AUCUNE ATTENTE SUSPENDUE.
  /// La version précédente faisait `await completer.future` : si `dispose()`
  /// annulait le [Timer] avant son échéance, `complete()` n'était jamais
  /// appelé et le `Future` restait suspendu À VIE, retenant ce `State`.
  /// Le corps est désormais appelé DIRECTEMENT depuis le callback du [Timer] :
  /// il n'existe plus aucun `Future` en attente à annuler ou à compléter.
  Timer? _bulleMatinaleTimer;

  // ★ fix #7 : cache pour éviter recalcul O(n²) à chaque rebuild
  List<ZtReunion>? _cachedReunionsPourCalc;
  ({ZtCourse? course, ZtPartant? cheval, ZtReunion? reunion})? _cachedMeilleurPari;
  ({ZtCourse? course, List<ZtPartant> top3, ZtReunion? reunion})? _cachedConseilIA;

  // ★ v10.68 : Présence IA Accueil — narratif + importance pour le glow
  IaNarrativeAccueilResult? _narratifAccueil;
  bool _narratifAccueilCharge = false;

  // ★ v10.69 : Sélections figées du jour lues depuis premium_widgets_selection_jour_v1
  // CLÉ : chargerSelectionsWidgetsPremiumDuJour() → appelé AU DÉMARRAGE et après chaque refresh
  // L'UI lit cette map EN PRIORITÉ 1 avant tout recalcul dynamique.
  Map<String, SelectionWidgetPremiumDuJour> _selectionsFigees = {};
  bool _selectionsFigeesChargees = false;

  ({ZtCourse? course, ZtPartant? cheval, ZtReunion? reunion}) get _meilleurPariCached {
    final reunions = _reunions;
    if (_cachedMeilleurPari != null && identical(_cachedReunionsPourCalc, reunions)) {
      return _cachedMeilleurPari!;
    }
    _cachedReunionsPourCalc = reunions;
    _cachedMeilleurPari = _meilleurPari;
    _cachedConseilIA = null; // invalider l'autre cache aussi
    return _cachedMeilleurPari!;
  }

  ({ZtCourse? course, List<ZtPartant> top3, ZtReunion? reunion}) get _conseilIACached {
    final reunions = _reunions;
    if (_cachedConseilIA != null && identical(_cachedReunionsPourCalc, reunions)) {
      return _cachedConseilIA!;
    }
    _cachedReunionsPourCalc = reunions;
    _cachedConseilIA = _conseilIA;
    _cachedMeilleurPari = null; // invalider l'autre cache aussi
    return _cachedConseilIA!;
  }

  Future<void> _charger({bool refresh = false}) async {
    if (refresh) {
      await DataRefreshService.instance.refresh();
    }
  }

  // ── Helpers ───────────────────────────────────────────────────────
  List<ZtCourse> get _toutesLesCourses =>
      _reunions.expand((r) => r.courses).toList();

  /// Les prochaines courses **avec leur réunion parente RÉELLE**, gardée par
  /// appartenance de l'objet (`identical(rc, c)`) au moment de la sélection.
  ///
  /// ★ MANDAT IDENTITE (§5.4) — DÉFAUT MESURÉ AVANT CORRECTION : l'accueil
  ///   retrouvait la réunion par le seul numéro de course
  ///   (`_reunions.firstWhere((r) => r.courses.any((rc) => rc.numCourse == c.numCourse))`)
  ///   et, à défaut, fabriquait une réunion bidon `ZtReunion(code:'?', lieu:'?')`.
  ///   Deux réunions du même programme peuvent porter un `C1` (R1C1 et R2C1) :
  ///   la ligne de R2C1 affichait alors le lieu de R1 et `_ouvrirCourse`
  ///   poussait `CourseDetailScreen` avec la MAUVAISE réunion parente.
  ///   Ici, le couple est constitué à la source, sur l'objet réel de la
  ///   réunion qui contient la course. Aucune reconstruction par numéro, par
  ///   nom, par réunion par défaut ou par date supposée. Une course sans
  ///   parent trouvé n'a pas de couple : elle reste affichée (lieu vide) mais
  ///   n'ouvre AUCUNE navigation spécifique.
  List<({ZtReunion? reunion, ZtCourse course})> get _prochainesCoursesCouples {
    final now = HomeScreen.maintenantProchainesCourses();
    final couples = <({ZtReunion? reunion, ZtCourse course})>[];
    for (final r in _reunions) {
      for (final c in r.courses) {
        if (!c.heureDateTime.isAfter(now.subtract(const Duration(minutes: 30)))) {
          continue;
        }
        couples.add((reunion: r, course: c));
      }
    }
    couples.sort((a, b) => a.course.heureDateTime.compareTo(b.course.heureDateTime));
    return couples;
  }

  /// Meilleur pari du jour : course avec partant #1 IA le plus confiant
  ({ZtCourse? course, ZtPartant? cheval, ZtReunion? reunion}) get _meilleurPari {
    ZtCourse? bestCourse;
    ZtPartant? bestCheval;
    ZtReunion? bestReunion;
    double bestScore = -1;

    for (final reunion in _reunions) {
      for (final course in reunion.courses) {
        if (course.partants.isEmpty) continue;
        final sorted = course.partantsParRangIA;
        if (sorted.isNotEmpty) {
          final top = sorted.first;
          if (top.scoreIA > bestScore) {
            bestScore = top.scoreIA;
            bestCheval = top;
            bestCourse = course;
            bestReunion = reunion;
          }
        }
      }
    }
    return (course: bestCourse, cheval: bestCheval, reunion: bestReunion);
  }

  /// Conseil IA du Jour — ★ v9.6 : fixé pour TOUTE la journée
  /// Logique : meilleur équilibre score IA + dotation + confiance
  ///   1. Score IA ≥ 85/100 obligatoire
  ///   2. Quinté+ EN PRIORITÉ si score ≥ 85
  ///   3. Sinon : meilleur score IA × dotation combinés
  ///   4. Si égalité : course la plus tôt (plus de temps pour se préparer)
  ///   5. Affichée toute la journée même si la course est terminée
  ({ZtCourse? course, List<ZtPartant> top3, ZtReunion? reunion}) get _conseilIA {
    ZtCourse? selected;
    ZtReunion? selectedReunion;
    double bestScore = -1;

    // ── Étape 1 : Quinté+ avec score IA ≥ 85 ──────────────────────────
    for (final reunion in _reunions) {
      for (final course in reunion.courses) {
        if (!course.isQuinte) continue;
        if (course.partants.isEmpty) continue;
        final top = course.partantsParRangIA;
        if (top.isEmpty) continue;
        final scoreIA = top.first.scoreIA;
        if (scoreIA < 85) continue; // Score minimum requis
        // Score pondéré : score IA + bonus dotation
        final scorePondere = scoreIA + (course.dotationInt > 100000 ? 8.0 : 3.0);
        if (scorePondere > bestScore) {
          bestScore = scorePondere;
          selected = course;
          selectedReunion = reunion;
        }
      }
    }

    // ── Étape 2 : Toutes courses avec score IA ≥ 85 ───────────────────
    if (selected == null) {
      bestScore = -1;
      for (final reunion in _reunions) {
        for (final course in reunion.courses) {
          if (course.partants.isEmpty) continue;
          final top = course.partantsParRangIA;
          if (top.isEmpty) continue;
          final scoreIA = top.first.scoreIA;
          if (scoreIA < 85) continue;
          // Score pondéré : score IA + dotation + heure (courses tôt favorisées)
          final heureBonus = course.heureDateTime.hour < 15 ? 2.0 : 0.0;
          final scorePondere = scoreIA
              + (course.dotationInt > 200000 ? 10.0 : course.dotationInt > 100000 ? 5.0 : 0.0)
              + heureBonus;
          if (scorePondere > bestScore) {
            bestScore = scorePondere;
            selected = course;
            selectedReunion = reunion;
          }
        }
      }
    }

    // ── Étape 3 : Fallback — meilleur score IA sans seuil minimum ─────
    if (selected == null) {
      bestScore = -1;
      for (final reunion in _reunions) {
        for (final course in reunion.courses) {
          if (course.partants.isEmpty) continue;
          final top = course.partantsParRangIA;
          if (top.isEmpty) continue;
          final scoreIA = top.first.scoreIA;
          final scorePondere = scoreIA
              + (course.isQuinte ? 15.0 : 0.0)
              + (course.dotationInt > 100000 ? 5.0 : 0.0);
          if (scorePondere > bestScore) {
            bestScore = scorePondere;
            selected = course;
            selectedReunion = reunion;
          }
        }
      }
    }

    if (selected == null) return (course: null, top3: [], reunion: null);
    final top3 = selected.partantsParRangIA.take(3).toList();
    return (course: selected, top3: top3, reunion: selectedReunion);
  }

  @override
  void initState() {
    super.initState();
    // ★ v9.85 : Bulle matinale de l'IA au 1er chargement du jour
    WidgetsBinding.instance.addPostFrameCallback((_) {
      // ★ H3 — Le sous-arbre peut avoir été démonté DANS LA MÊME FRAME que
      //   `initState()` (remplacement de route, destruction du parent).
      //   Sans ce garde, le callback s'exécuterait après `dispose()` :
      //   il armerait un minuteur sur un `State` mort et AJOUTERAIT un
      //   listener sur le `NavigationNotifier` qui ne serait jamais retiré
      //   (`dispose()` étant déjà passé) → fuite définitive.
      if (!mounted) return;
      _declencherBulleMatinale();
      // ★ v10.63 : écouter les changements de navigation pour synchroniser le bandeau
      // ⚠ La référence est GARDÉE : `dispose()` ne doit pas relire le Provider.
      final navNotifier = context.read<NavigationNotifier>();
      _navNotifier = navNotifier;
      navNotifier.addListener(_onNavigationChange);
      // ★ v10.68 : charger le narratif accueil (glow IA)
      _chargerNarratifAccueil();
      // ★ v10.69 : charger immédiatement les sélections figées
      _chargerSelectionsFigees();
    });
  }

  @override
  void dispose() {
    // ★ v10.63 : retirer le listener pour éviter les fuites mémoire
    // ⚠ On utilise la référence capturée : relire le Provider ici lèverait
    // « Looking up a deactivated widget's ancestor is unsafe » et
    // interromprait le démontage des éléments suivants.
    _navNotifier?.removeListener(_onNavigationChange);
    _navNotifier = null;
    // ⚠ Le minuteur de la bulle matinale doit être annulé AVANT `super.dispose()`
    // pour ne laisser aucune référence pendante après le démontage.
    _bulleMatinaleTimer?.cancel();
    _bulleMatinaleTimer = null;
    super.dispose();
  }

  /// ★ v10.63 : détecté le retour vers Home depuis Conseils IA
  /// → force recalcul du bandeau pour afficher l'état à jour.
  void _onNavigationChange() {
    final navNotifier = context.read<NavigationNotifier>();
    final nouvelIndex = navNotifier.index;
    // Retour sur Home (0) depuis Conseils IA (1) ou autre onglet
    if (nouvelIndex == 0 && _dernierIndexNav != 0) {
      final reunions = DataRefreshService.instance.reunions;
      if (reunions.isNotEmpty) {
        AlertService.instance.recalculerCoursesConseilIA(reunions);
      }
    }
    _dernierIndexNav = nouvelIndex;
  }

  // ★ v10.55 — Délègue à premium_utils (helper centralisé — plus de duplication).
  // Ancienne fonction locale _typePariEtNumerosPourCourse supprimée.

  // ── ★ v10.69 : Chargement des sélections figées ──────────────────────────

  /// Charge depuis SharedPreferences les sélections figées du jour pour
  /// conseilJour et meilleurPari.
  /// PRIORITÉ 1 : ces sélections sont affichées telles quelles — sans recalcul.
  /// Rappelé après chaque _declencherBulleMatinale() pour garantir la cohérence.
  Future<void> _chargerSelectionsFigees() async {
    try {
      final sels = await IaMemoryService.instance
          .chargerSelectionsWidgetsPremiumDuJour(DateTime.now());
      if (!mounted) return;
      setState(() {
        _selectionsFigees = sels;
        _selectionsFigeesChargees = true;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() { _selectionsFigeesChargees = true; });
    }
  }

  // ── ★ v10.68 : Présence IA Accueil ───────────────────────────────────────

  /// Charge le narratif accueil (cache-first) pour alimenter le glow.
  /// Silencieux : ne bloque jamais le chargement principal de la page.
  Future<void> _chargerNarratifAccueil() async {
    try {
      final prefs  = await SharedPreferences.getInstance();
      final pseudo = prefs.getString('profil_nom') ?? '';
      final ctx    = _buildContextNarratifAccueil(pseudo);
      final result = await IaNarrativeMemoryService().obtenirNarratifAccueil(ctx);
      if (!mounted) return;
      setState(() {
        _narratifAccueil       = result;
        _narratifAccueilCharge = true;
      });
    } catch (_) {
      // Silencieux — la présence IA est un bonus, jamais bloquant
      if (!mounted) return;
      setState(() { _narratifAccueilCharge = true; });
    }
  }

  /// Construit le contexte narratif depuis les données en mémoire pour l'accueil.
  IaNarrativeContext _buildContextNarratifAccueil(String pseudo) {
    final svc     = IaMemoryService.instance;
    final rapports = svc.rapports;
    final now     = DateTime.now();
    final today   = DateTime(now.year, now.month, now.day);

    // ── Rapport du jour / hier ──────────────────────────────────────────
    RapportJournalier? rapportJour;
    RapportJournalier? rapportHier;
    try {
      rapportJour = rapports.firstWhere((r) {
        final d = DateTime(r.date.year, r.date.month, r.date.day);
        return d == today;
      });
    } catch (_) {}
    try {
      final hier = today.subtract(const Duration(days: 1));
      rapportHier = rapports.firstWhere((r) {
        final d = DateTime(r.date.year, r.date.month, r.date.day);
        return d == hier;
      });
    } catch (_) {}

    // ── Tendances 7j ─────────────────────────────────────────────────────
    double taux7j = 0.0;
    double taux7jPrecedent = 0.0;
    try {
      final r7 = rapports.where((r) {
        final diff = today.difference(DateTime(r.date.year, r.date.month, r.date.day)).inDays;
        return diff >= 1 && diff <= 7 && r.nbAvecResultat > 0;
      }).toList();
      final rP = rapports.where((r) {
        final diff = today.difference(DateTime(r.date.year, r.date.month, r.date.day)).inDays;
        return diff >= 8 && diff <= 14 && r.nbAvecResultat > 0;
      }).toList();
      // ★ PC-15 / BL2-A14 — TAUX GLOBAL, PAS MOYENNE DES TAUX JOURNALIERS.
      //   L'ancien calcul `fold(tauxGagnant) / n / 100` faisait la moyenne NON
      //   PONDÉRÉE des taux journalistiers : une journée à 1 course pèse autant
      //   qu'une journée à 10 courses. Le taux affiché est celui du critère
      //   « favori IA classé 1er » (tauxGagnant du RapportJournalier), donc son
      //   numérateur et son dénominateur authentiques s'agrègent :
      //   Σ favoriGagnant / Σ nbAvecResultat. Aucune autre définition de réussite
      //   n'est mélangée ici (ni TOP3, ni TOP5, ni pari conseillé).
      final int nb7 = r7.fold(0, (s, r) => s + r.nbAvecResultat);
      final int g7 = r7.fold(0, (s, r) => s + r.favoriGagnant);
      if (nb7 > 0) taux7j = g7 / nb7;
      final int nbP = rP.fold(0, (s, r) => s + r.nbAvecResultat);
      final int gP = rP.fold(0, (s, r) => s + r.favoriGagnant);
      if (nbP > 0) taux7jPrecedent = gP / nbP;
    } catch (_) {}

    // ── Discipline forte 14j ──────────────────────────────────────────────
    String meilleureDiscipline = '';
    try {
      final r14 = rapports.where((r) {
        return today.difference(DateTime(r.date.year, r.date.month, r.date.day)).inDays <= 14
            && r.parDiscipline.isNotEmpty;
      }).toList();
      if (r14.isNotEmpty) {
        // ★ PC-15 / BL2-A14 — MÊME DÉFAUT corrigé ici : la discipline « forte »
        //   était désignée par la moyenne NON PONDÉRÉE des taux journaliers de
        //   la discipline (une journée à 1 course pesait comme une journée à 10).
        //   On agrège désormais les observations authentiques de la discipline :
        //   Σ favoriGagnant / Σ nbCourses, sur les seules journées de la fenêtre.
        final numDisc = <String, int>{};
        final denDisc = <String, int>{};
        for (final r in r14) {
          for (final d in r.parDiscipline) {
            if (d.discipline.isNotEmpty && d.nbCourses > 0) {
              numDisc[d.discipline] = (numDisc[d.discipline] ?? 0) + d.favoriGagnant;
              denDisc[d.discipline] = (denDisc[d.discipline] ?? 0) + d.nbCourses;
            }
          }
        }
        if (denDisc.isNotEmpty) {
          String? meilleure;
          double meilleurTaux = -1.0;
          for (final e in denDisc.entries) {
            if (e.value <= 0) continue;
            final t = (numDisc[e.key] ?? 0) / e.value;
            if (t > meilleurTaux) {
              meilleurTaux = t;
              meilleure = e.key;
            }
          }
          if (meilleure != null) meilleureDiscipline = meilleure;
        }
      }
    } catch (_) {}

    // ── Type de pari stable 14j ───────────────────────────────────────────
    String? typePariStable;
    try {
      final r14 = rapports.where((r) {
        return today.difference(DateTime(r.date.year, r.date.month, r.date.day)).inDays <= 14
            && r.parTypePari.isNotEmpty;
      }).toList();
      if (r14.isNotEmpty) {
        // ★ PC-15 / BL2-A14 — MÊME DÉFAUT corrigé : le type de pari était
        //   classé par moyenne NON PONDÉRÉE des taux journaliers. On agrège
        //   les observations authentiques : Σ nbFavoriGagnant / Σ nbPronostiques.
        final numType = <String, int>{};
        final denType = <String, int>{};
        for (final r in r14) {
          for (final tp in r.parTypePari) {
            if (tp.typePari.isNotEmpty && tp.nbPronostiques > 0) {
              numType[tp.typePari] =
                  (numType[tp.typePari] ?? 0) + tp.nbFavoriGagnant;
              denType[tp.typePari] =
                  (denType[tp.typePari] ?? 0) + tp.nbPronostiques;
            }
          }
        }
        if (denType.isNotEmpty) {
          String? meilleur;
          double meilleurTaux = -1.0;
          for (final e in denType.entries) {
            if (e.value <= 0) continue;
            final t = (numType[e.key] ?? 0) / e.value;
            if (t > meilleurTaux) {
              meilleurTaux = t;
              meilleur = e.key;
            }
          }
          typePariStable = meilleur;
        }
      }
    } catch (_) {}

    // ── Streaks premium ───────────────────────────────────────────────────
    final streakConseil   = svc.calculerStreakPremium(sourceWidget: 'conseilJour',   dateReference: today);
    final streakMeilleur  = svc.calculerStreakPremium(sourceWidget: 'meilleurPari',  dateReference: today);
    final streakEquilibre = svc.calculerStreakPremium(sourceWidget: 'topEquilibre',  dateReference: today);
    final streakSur       = svc.calculerStreakPremium(sourceWidget: 'plusSur',       dateReference: today);
    final streakRentable  = svc.calculerStreakPremium(sourceWidget: 'plusRentable',  dateReference: today);

    // ── ★ PC-15 / BL2-A15 — WIDGET PREMIUM LE PLUS STABLE ────────────────────
    //   Le champ recevait `''` en dur alors que les cinq séries sont déjà
    //   calculées juste au-dessus (`calculerStreakPremium`). On désigne le
    //   widget au streak MAXIMAL, et seulement si :
    //     • le maximum est ≥ 2 jours — seuil d'affichage existant
    //       (`PremiumStreak.actif`), sous lequel aucune série n'est
    //       présentable (aucun chiffre nouveau n'est introduit) ;
    //     • le maximum est UNIQUE — deux widgets à égalité ne permettent pas
    //       de désigner « le plus stable » ; on laisse alors l'état
    //       INDISPONIBLE plutôt que de trancher arbitrairement.
    //   Sinon `''` : « indisponible », jamais « aucun ».
    String widgetPremiumLePlusStable = '';
    {
      final Map<String, int> streaks = {
        'conseilJour':   streakConseil.jours,
        'meilleurPari':  streakMeilleur.jours,
        'topEquilibre':  streakEquilibre.jours,
        'plusSur':       streakSur.jours,
        'plusRentable':  streakRentable.jours,
      };
      int maxStreak = 0;
      for (final j in streaks.values) {
        if (j > maxStreak) maxStreak = j;
      }
      if (maxStreak >= 2) {
        final exAequo = streaks.entries
            .where((e) => e.value == maxStreak)
            .map((e) => e.key)
            .toList();
        if (exAequo.length == 1) widgetPremiumLePlusStable = exAequo.first;
      }
    }

    final signalExpert = meilleureDiscipline.isNotEmpty || typePariStable != null;

    return IaNarrativeContext(
      pseudoUtilisateur:         pseudo,
      nbCoursesJour:             rapportJour?.nbAvecResultat ?? 0,
      nbBonnesCoursesJour:       rapportJour != null
          ? ((rapportJour.tauxGagnant / 100) * rapportJour.nbAvecResultat).round() : 0,
      nbCoursesHier:             rapportHier?.nbAvecResultat ?? 0,
      nbBonnesCoursesHier:       rapportHier != null
          ? ((rapportHier.tauxGagnant / 100) * rapportHier.nbAvecResultat).round() : 0,
      // ★ PC-15 / BL2-A15 — `null` et non `0` : AUCUNE source authentique de
      //   ROI n'existe dans ce contexte (`RapportJournalier` ne porte aucun
      //   champ de retour sur mise). Écrire `0` affirmait « ROI nul » alors
      //   qu'il s'agit de « non mesuré ». Un ROI réellement nul se lirait
      //   `0.0` et serait distingué par `ctx.aRoiJour`. Aucun calcul
      //   financier n'a été créé : ces deux champs n'ont aucun consommateur.
      roiJour:                   null,
      roiHier:                   null,
      streakPlusSur:             streakSur.jours,
      streakMeilleurPari:        streakMeilleur.jours,
      streakTopEquilibre:        streakEquilibre.jours,
      streakPlusRentable:        streakRentable.jours,
      streakConseilJour:         streakConseil.jours,
      taux7j:                    taux7j,
      taux7jPrecedent:           taux7jPrecedent,
      meilleureDiscipline:       meilleureDiscipline,
      widgetPremiumLePlusStable: widgetPremiumLePlusStable,
      typePariLePlusStable:      typePariStable,
      // ★ PC-15 / BL2-A15 — `null` ASSUMÉ ET DOCUMENTÉ. Aucun indicateur
      //   statistique n'a été inventé pour alimenter un champ qui n'a aucun
      //   consommateur. Le symétrique du « plus stable » (taux MINIMAL)
      //   demanderait un critère de significativité pour ne pas confondre
      //   « instable » et « peu joué ». Limite consignée au registre PC-15.
      typePariLePlusInstable:    null,
      signalExpertDisponible:    signalExpert,
    );
  }

  /// Ouvre la bulle IA premium (bottom sheet) au clic sur l'icône 🧠.
  /// Max 2 phrases — interaction volontaire uniquement.
  void _ouvrirBulleIA() {
    final result  = _narratifAccueil;
    final message = result?.message ?? '';
    if (message.trim().isEmpty) return;

    showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (_) => _IaBulleBottomSheet(
        message   : message,
        importance: result?.importance ?? IaNarrativeImportance.normal,
      ),
    );
  }

  // ── Fin v10.68 ────────────────────────────────────────────────────────────

  void _declencherBulleMatinale() {
    // ★ H1 — Minuteur annulable, SANS `Completer` ni attente suspendue.
    //   L'ancienne version faisait `await completer.future` : si `dispose()`
    //   annulait le [Timer] avant son échéance, `complete()` n'était jamais
    //   appelé, le `Future` restait suspendu À VIE et retenait ce `State`.
    //   Ici le corps est appelé DIRECTEMENT depuis le callback du [Timer] :
    //   il n'y a plus aucun `Future` en attente, donc rien à compléter.
    //   Délai : 2 s, INCHANGÉ.
    _bulleMatinaleTimer?.cancel();
    _bulleMatinaleTimer = Timer(const Duration(seconds: 2), () {
      // Le minuteur a fait son office : on relâche la référence.
      _bulleMatinaleTimer = null;
      // Double barrière : `cancel()` empêche déjà l'exécution du callback,
      // ce garde couvre le cas d'un callback déjà placé dans la file au
      // moment exact du démontage.
      if (!mounted) return;
      // `unawaited` : le callback du [Timer] est synchrone et ne peut pas
      // attendre. Les erreurs ne sont PAS ignorées : elles sont journalisées
      // explicitement (voir `catchError` ci-dessous), ce qui préserve la
      // traçabilité qu'offrait l'ancien `Future.delayed` non capturé.
      unawaited(_afficherBulleMatinale().catchError(
        (Object erreur, StackTrace pile) {
          debugPrint('[HomeScreen] _afficherBulleMatinale a échoué : $erreur');
          debugPrint('$pile');
        },
      ));
    });
  }

  /// Corps historique de la bulle matinale, inchangé.
  Future<void> _afficherBulleMatinale() async {
    final svc       = IaPersonalityService.instance;
    final reunions  = DataRefreshService.instance.reunions;
    final nbCourses = reunions.fold<int>(0, (sum, r) => sum + r.courses.length);
    final conseil   = _conseilIACached;
    final meilleur  = _meilleurPariCached;

    // ★ v10.71 : Protection anti-régénération
    // Si les sélections figées du jour existent déjà (conseilJour + meilleurPari),
    // ne pas recalculer — le figeage est idempotent via obtenirOuCreerSelectionWidgetPremiumDuJour
    // mais on saute le calcul des premiums pour éviter tout effacement accidentel.
    final selsExistantes = _selectionsFigees;
    final conseilFige  = selsExistantes['conseilJour'];
    final meilleurFige = selsExistantes['meilleurPari'];
    final dejaFige = (conseilFige != null && conseilFige.estValide)
                  && (meilleurFige != null && meilleurFige.estValide);
    debugPrint('[WIDGET_HOME] _declencherBulleMatinale : dejaFige=$dejaFige'
        ' | conseilFige=${conseilFige?.nomCourse}'
        ' | meilleurFige=${meilleurFige?.nomCourse}');
    // ★ v10.71 : Ne recalculer les premiums et le figeage QUE si pas encore figés
    if (!dejaFige) {
    // typePari + numeros calculés dynamiquement depuis la course réelle
    // (plus de dépendance aux pronostics IA mémorisés → données toujours cohérentes).
    // → Validation stricte de l'étoile ⭐ calendrier (pas de fausse étoile).
    final premiums = <PremiumPronosticDuJour>[];

    // ── Conseil IA du Jour ──────────────────────────────────────────
    if (conseil.course != null && conseil.reunion != null) {
      final keyConseil = buildCourseKey(
        reunionCode: conseil.reunion!.code,
        numCourse:   conseil.course!.numCourse,
        dateStr:     conseil.course!.dateStr,
      );
      // ★ A-2 : validation CALENDAIRE RÉELLE (et non `isNotEmpty`).
      //   `isNotEmpty` laissait passer `R1C3_` (dateStr vide) et toute date
      //   aberrante, qui se retrouvaient rangées sous la date du téléphone.
      //   `dateDepuisCourseKey` exige une date réelle et retourne null sinon.
      if (dateDepuisCourseKey(keyConseil) != null) {
        // ★ v10.54 : typePari + numeros calculés depuis la course réelle
        final (tp: typePariConseil, nums: numerosConseil) =
            typePariEtNumerosPourCourse(conseil.course!); // ★ v10.55 → premium_utils
        // ★ BLOC 3 / LOT 3 — A18 : UNE ABSTENTION N'EST PAS UN PRONOSTIC.
        //   `typePariEtNumerosPourCourse` rend « À surveiller » et ZÉRO numéro
        //   quand la décision commune est une abstention. Un
        //   `PremiumPronosticDuJour` est un pronostic ENREGISTRÉ : l'y inscrire
        //   ferait entrer une abstention dans l'historique et la statistique.
        if (numerosConseil.isNotEmpty) {
        premiums.add(PremiumPronosticDuJour(
          courseKey:    keyConseil,
          typePari:     typePariConseil,
          numeros:      numerosConseil,
          sourceWidget: 'conseilJour',
        ));
        // ★ v10.54 : log debug enregistrement premium
        debugPrint('[Premium][conseilJour] courseKey=$keyConseil'
            ' | typePari=$typePariConseil'
            ' | numeros=$numerosConseil (${numerosConseil.length} cheval(aux))');
        }
      }
    }

    // ── Meilleur Pari du Jour ───────────────────────────────────────
    if (meilleur.course != null && meilleur.reunion != null &&
        meilleur.cheval != null) {
      final keyMeilleur = buildCourseKey(
        reunionCode: meilleur.reunion!.code,
        numCourse:   meilleur.course!.numCourse,
        dateStr:     meilleur.course!.dateStr,
      );
      // ★ A-2 : idem — date réelle exigée, `isNotEmpty` était insuffisant.
      if (dateDepuisCourseKey(keyMeilleur) != null) {
        // ★ v10.54 : typePari + numeros calculés depuis la course réelle
        // CORRECTION BUG : avant → [meilleur.cheval!.numero] (1 seul)
        // après → tous les chevaux du pari conseillé (ex: 4 pour Quarté+)
        final (tp: typePariMeilleur, nums: numerosMeilleur) =
            typePariEtNumerosPourCourse(meilleur.course!); // ★ v10.55 → premium_utils
        // ★ BLOC 3 / LOT 3 — A18 : même règle que pour `conseilJour` — une
        //   abstention (zéro numéro) n'entre pas dans l'historique premium.
        if (numerosMeilleur.isNotEmpty) {
        premiums.add(PremiumPronosticDuJour(
          courseKey:    keyMeilleur,
          typePari:     typePariMeilleur,
          numeros:      numerosMeilleur,
          sourceWidget: 'meilleurPari',
        ));
        // ★ v10.54 : log debug enregistrement premium
        debugPrint('[Premium][meilleurPari] courseKey=$keyMeilleur'
            ' | typePari=$typePariMeilleur'
            ' | numeros=$numerosMeilleur (${numerosMeilleur.length} cheval(aux))');
        }
      }
    }

    if (premiums.isNotEmpty) {
      await IaMemoryService.instance.enregistrerPronosticsPremiumDuJour(premiums);
    }

    // ★ v10.62 — Figeage des widgets premium Home (conseilJour + meilleurPari)
    // Pattern get-or-create : sauvegarde uniquement si valide, idempotent.
    // Ne bloque pas les autres widgets, ni l'analyse, ni les cours générales.
    final aujourd = DateTime.now();
    final dateKeyAujourd = '${aujourd.year}-${aujourd.month.toString().padLeft(2,'0')}-${aujourd.day.toString().padLeft(2,'0')}';

    // ── Conseil IA du Jour ──────────────────────────────────────────────────
    if (conseil.course != null && conseil.reunion != null) {
      final keyConseil = buildCourseKey(
        reunionCode: conseil.reunion!.code,
        numCourse:   conseil.course!.numCourse,
        dateStr:     conseil.course!.dateStr,
      );
      if (keyConseil.isNotEmpty) {
        final (tp: tpConseil, nums: numsConseil) =
            typePariEtNumerosPourCourse(conseil.course!);
        //  ★ BLOC 3 / LOT 3 — A18 : le libellé d'abstention (« À surveiller »)
        //  n'est PAS un type de pari jouable. `isNotEmpty` seul ne suffit donc
        //  plus à qualifier une recommandation positive : l'abstention est
        //  nommée et exclue explicitement.
        if (tpConseil.isNotEmpty &&
            tpConseil != 'À surveiller' &&
            numsConseil.isNotEmpty) {
          await IaMemoryService.instance.obtenirOuCreerSelectionWidgetPremiumDuJour(
            date:        aujourd,
            sourceWidget: 'conseilJour',
            calculerSelection: () => SelectionWidgetPremiumDuJour(
              dateKey:     dateKeyAujourd,
              sourceWidget: 'conseilJour',
              courseKey:   keyConseil,
              typePari:    tpConseil,
              numeros:     numsConseil,
              nomCourse:   conseil.course!.nom,
              hippodrome:  conseil.reunion!.lieu,
              heure:       conseil.course!.heure,
              score:       conseil.course!.confianceIA,
              createdAt:   aujourd,
            ),
          );
        }
      }
    }

    // ── Meilleur Pari du Jour ───────────────────────────────────────────────
    if (meilleur.course != null && meilleur.reunion != null &&
        meilleur.cheval != null) {
      final keyMeilleur = buildCourseKey(
        reunionCode: meilleur.reunion!.code,
        numCourse:   meilleur.course!.numCourse,
        dateStr:     meilleur.course!.dateStr,
      );
      if (keyMeilleur.isNotEmpty) {
        final (tp: tpMeilleur, nums: numsMeilleur) =
            typePariEtNumerosPourCourse(meilleur.course!);
        //  ★ BLOC 3 / LOT 3 — A18 : idem `conseilJour` — l'abstention est
        //  exclue explicitement, jamais prise pour une recommandation positive.
        if (tpMeilleur.isNotEmpty &&
            tpMeilleur != 'À surveiller' &&
            numsMeilleur.isNotEmpty) {
          await IaMemoryService.instance.obtenirOuCreerSelectionWidgetPremiumDuJour(
            date:        aujourd,
            sourceWidget: 'meilleurPari',
            calculerSelection: () => SelectionWidgetPremiumDuJour(
              dateKey:     dateKeyAujourd,
              sourceWidget: 'meilleurPari',
              courseKey:   keyMeilleur,
              typePari:    tpMeilleur,
              numeros:     numsMeilleur,
              nomCourse:   meilleur.course!.nom,
              hippodrome:  meilleur.reunion!.lieu,
              heure:       meilleur.course!.heure,
              chevalNom:   meilleur.cheval!.nom,
              score:       meilleur.cheval!.scoreIA,
              createdAt:   aujourd,
            ),
          );
        }
      }
    }
    // ── Fin figeage v10.62 ──────────────────────────────────────────────────
    } // ★ v10.71 : fin guard anti-régénération if (!dejaFige)

    // ★ v10.23 : recalcul immédiat + résumé Conseil IA matinal
    final nbConseil = await AlertService.instance.recalculerCoursesConseilIA(reunions);
    final messageConseil = await AlertService.instance.verifierCoursesConseilIA(reunions);

    // Message bulle principal de l'IA
    // ★ PC-15 / BL2-A21 — RACCORDEMENT MANQUANT COMBLÉ.
    //   `messageMatin()` accepte un prénom d'utilisateur, mais `messageBulle()`
    //   n'était appelé qu'avec `nbCourses` et `courseDuJour` : son paramètre
    //   `nomUtilisateur` gardait sa valeur par défaut `''`, et `messageMatin`
    //   retombait donc TOUJOURS sur `prenom = 'toi'`. Le message du matin
    //   n'était donc jamais personnalisé alors que le prénom est déjà
    //   disponible ici (`svc.prenom`, alimenté par `ia_prenom`, défaut
    //   'Aria'). Aucun nouveau système de messages : on transmet le prénom
    //   existant. Le type reste `info` (donc soumis au cooldown 30 min déjà
    //   en place dans `IaBubbleOverlayState._afficher`).
    final message = svc.messageBulle(
      nomUtilisateur: svc.prenom,
      nbCourses:       nbCourses,
      courseDuJour:    conseil.course?.nom,
    );
    IaBubbleOverlayState.afficher(message);

    // ★ v10.23 : si message Conseil IA différent, l'afficher après 4 secondes
    if (messageConseil != null && messageConseil.isNotEmpty) {
      await Future.delayed(const Duration(seconds: 4));
      if (!mounted) return;
      IaBubbleOverlayState.afficher(messageConseil);
    }
    // Ignorer nbConseil — seulement pour déclencher le recalcul
    debugPrint('[HomeScreen] Conseil IA : $nbConseil courses trouvées');

    // ★ v10.69 : recharger les sélections figées APRÈS leur création (get-or-create)
    // Les widgets _buildConseilIA() et _buildMeilleurPari() les liront maintenant.
    _chargerSelectionsFigees();
  }

  @override
  Widget build(BuildContext context) {
    // Écoute le DataRefreshService pour se reconstruire automatiquement
    final svc = context.watch<DataRefreshService>();
    final loading = svc.loading;
    final error = svc.lastError;

    // ★ BLOC 3 / LOT 3 — A04 : L'ISSUE TYPÉE DÉCIDE DES DEUX ÉTATS TERMINAUX.
    //
    //   DÉFAUT MESURÉ (A04-1, avant correction) : au montage, avant toute
    //   tentative, `loading == false`, `lastError == null` et `_reunions` vide
    //   ⇒ l'accueil rendait `_buildVide()`, c'est-à-dire « Aucune course
    //   disponible » — une ABSENCE DE COURSE annoncée alors qu'AUCUNE
    //   information n'avait encore été obtenue. Mesure :
    //   `loader=false absenceAnnoncee=true titreErreur=false`.
    //
    //   APRÈS : le seul cas qui autorise la phrase « Aucune course
    //   disponible » est `aucuneCourse` — la source a RÉPONDU et a confirmé
    //   une journée vide. Tant qu'aucune tentative n'a eu lieu (`null` ou
    //   `inconnue`), l'écran montre l'ATTENTE existante (`_buildLoader()`,
    //   inchangé), sans jamais déclencher d'acquisition supplémentaire :
    //   cette lecture est purement dérivée de l'état publié par le service.
    final issue = svc.derniereIssue;
    final bool attenteSansIssue = issue == null || issue == IssueChargement.inconnue;
    final bool journeeConfirmeeVide = issue == IssueChargement.aucuneCourse;

    return Scaffold(
      backgroundColor: const Color(0xFF0D1B2A),
      body: SafeArea(
        child: RefreshIndicator(
          color: const Color(0xFF4CAF7D),
          backgroundColor: const Color(0xFF1A3A5C),
          onRefresh: () => _charger(refresh: true),
          child: SingleChildScrollView(
            physics: const AlwaysScrollableScrollPhysics(),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _buildHeader(),
                // ── Indicateur de rafraîchissement discret ──────────────
                // Affiché en haut SEULEMENT si aucune donnée locale n'est
                // disponible (premier démarrage ou cache expiré).
                // Si le cache local est chargé, on montre les données
                // immédiatement et l'indicateur spinning du header suffit.
                if (loading && _reunions.isEmpty) _buildLoader(),
                // ★ BLOC 3 / LOT 3 — A04-1 : ATTENTE SANS ISSUE.
                //   Aucune tentative n'a encore abouti (ou aucune n'a eu lieu)
                //   ⇒ on montre l'attente existante, JAMAIS « Aucune course ».
                //   Aucun nouvel appel n'est déclenché ici.
                if (!loading &&
                    attenteSansIssue &&
                    error == null &&
                    _reunions.isEmpty)
                  _buildLoader(),
                // ── Erreur réseau (seulement si pas de données en cache) ─
                if (!loading && error != null && _reunions.isEmpty) _buildError(),
                // ── Données disponibles (cache local ou réseau) ──────────
                if (_reunions.isNotEmpty) ...[
                  // Bandeau discret "Mise à jour en cours..." si rafraîchissement réseau actif
                  if (loading) _buildRefreshBanner(),
                  // ★ BLOC 3 / LOT 3 — A04-7 : PANNE D'ACTUALISATION AVEC
                  //   PROGRAMME CONSERVÉ.
                  //
                  //   DÉFAUT MESURÉ (A04-7, avant correction) : `_buildError()`
                  //   est gardé par `_reunions.isEmpty`. Dès que des données
                  //   restent à l'écran, `lastError` est renseigné côté service
                  //   mais RIEN n'en parle : ni la provenance (cache), ni la
                  //   cause, ni un moyen de réessayer. Mesure :
                  //   `cause=false reessayer=false`.
                  //
                  //   APRÈS : un BANDEAU informatif, sous les cartes conservées
                  //   (aucune course n'est retirée), nomme la provenance, la
                  //   cause réelle de l'échec, et offre « Réessayer » branché
                  //   sur `_charger(refresh: true)` — le mécanisme EXISTANT.
                  //   Quand l'actualisation réussit, le service remet
                  //   `lastError` à `null` et le bandeau disparaît de lui-même.
                  if (!loading && error != null) _buildBandeauErreurDonneesConservees(),
                  _buildStatsBanner(),
                  const SizedBox(height: 16),
                  _buildJournalIACard(),            // ★ v9.89
                  const SizedBox(height: 8),
                  _buildRaccourciCalendrier(),      // ★ v10.27
                  const SizedBox(height: 10),
                  _buildBandeauConseilIA(),         // ★ v10.23
                  const SizedBox(height: 10),
                  _buildJourneeExpress(),           // ★ v10.24
                  const SizedBox(height: 10),
                  _buildConseilIA(),
                  const SizedBox(height: 20),
                  _buildMeilleurPari(),
                  const SizedBox(height: 20),
                  _buildProchainesCourses(),
                  const SizedBox(height: 20),
                  _buildReunions(),
                  const SizedBox(height: 24),
                ],
                // ── Vide : seulement si chargement terminé et vraiment 0 course ─
                //
                // ★ BLOC 3 / LOT 2 — A21. AVANT : cette condition ne regardait
                //   que `!loading && _reunions.isEmpty`. Quand une PANNE était
                //   en cours (`error != null`), l'écran affichait donc
                //   `_buildError()` ET `_buildVide()` — c'est-à-dire, sous la
                //   panne, la phrase « Aucune course disponible ». Une panne
                //   réseau était ainsi présentée comme une absence réelle de
                //   courses (§2).
                //   APRÈS : l'état « vide » est réservé au cas où AUCUNE erreur
                //   n'est connue. Si `error != null`, seul `_buildError()`
                //   s'affiche.
                //
                // ★ BLOC 3 / LOT 3 — A04-1 : ET SEULEMENT SI LA SOURCE A
                //   CONFIRMÉ LA JOURNÉE VIDE (`issue == aucuneCourse`).
                //   Sans cette garde, le montage — où aucune tentative n'a
                //   encore eu lieu (`issue == null`) — annonçait « Aucune
                //   course disponible ». Une absence ne se déclare que sur un
                //   fait : la réponse 200 avec zéro réunion. Aucun appel
                //   supplémentaire n'est déclenché.
                if (!loading &&
                    _reunions.isEmpty &&
                    error == null &&
                    journeeConfirmeeVide)
                  _buildVide(),
              ],
            ),
          ),
        ),
      ),
    );
  }

  // ── Header ────────────────────────────────────────────────────────
  Widget _buildHeader() {
    final now = DateTime.now();
    final jours = ['Lun', 'Mar', 'Mer', 'Jeu', 'Ven', 'Sam', 'Dim'];
    final mois = ['Jan', 'Fév', 'Mar', 'Avr', 'Mai', 'Juin', 'Juil', 'Août', 'Sep', 'Oct', 'Nov', 'Déc'];
    final jourNom = jours[now.weekday - 1];
    final moisNom = mois[now.month - 1];

    return Container(
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 14),
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          colors: [Color(0xFF0D1B2A), Color(0xFF1A3A5C)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: const Color(0xFF4CAF7D).withValues(alpha: 0.15),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: const Color(0xFF4CAF7D).withValues(alpha: 0.4)),
            ),
            child: const Text('🏇', style: TextStyle(fontSize: 24)),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('Pronostic Hippique',
                    style: TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.bold)),
                Text('$jourNom ${now.day} $moisNom ${now.year} • PMU IA',
                    style: TextStyle(color: Colors.white.withValues(alpha: 0.55), fontSize: 14)),
              ],
            ),
          ),
          if (context.watch<DataRefreshService>().loading)
            const SizedBox(
              width: 22, height: 22,
              child: CircularProgressIndicator(color: Color(0xFF4CAF7D), strokeWidth: 2),
            ),
          const SizedBox(width: 6),
          GestureDetector(
            onTap: () => _charger(refresh: true),
            child: Container(
              width: 40, height: 40,
              decoration: BoxDecoration(
                color: const Color(0xFF1A3A5C),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: const Color(0xFF4CAF7D).withValues(alpha: 0.4)),
              ),
              child: const Icon(Icons.refresh, color: Color(0xFF4CAF7D), size: 18),
            ),
          ),
        ],
      ),
    );
  }

  // ── Stats Banner ──────────────────────────────────────────────────
  Widget _buildStatsBanner() {
    final totalCourses = _toutesLesCourses.length;
    final totalChevaux = _toutesLesCourses.fold(0, (s, c) => s + c.partants.length);
    final totalReunions = _reunions.length;
    final quinte = _toutesLesCourses.where((c) => c.isQuinte).length;

    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 16),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [Color(0xFF1A3A5C), Color(0xFF0D2235)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFF4CAF7D).withValues(alpha: 0.3)),
      ),
      // ★ CORRECTION BLOC 1 §4 (17/12/2026) — DÉBORDEMENT MESURÉ : 118 px à
      //   droite, `Row:home_screen.dart:949:14`, contraintes `0<=w<=298.0`,
      //   taille 298×68. CAUSE : les quatre statistiques et les trois
      //   séparateurs étaient placés SANS AUCUNE CONTRAINTE DE LARGEUR ; leur
      //   largeur naturelle cumulée dépassait la place disponible. Chaque
      //   statistique est désormais portée par un `Expanded` (bornée au quart
      //   de la place restante) et son libellé est ajusté à l'échelle
      //   (`BoxFit.scaleDown`) au lieu d'être coupé : AUCUNE information n'est
      //   retirée, aucun texte n'est tronqué, aucune erreur Flutter masquée.
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceAround,
        children: [
          Expanded(child: _stat('🏟️', '$totalReunions', 'Réunions')),
          _dividerV(),
          Expanded(child: _stat('🏁', '$totalCourses', 'Courses')),
          _dividerV(),
          Expanded(child: _stat('🐴', '$totalChevaux', 'Chevaux')),
          _dividerV(),
          Expanded(child: _stat('⭐', '$quinte', 'Quinté+')),
        ],
      ),
    );
  }

  Widget _stat(String emoji, String value, String label) => Column(
    mainAxisSize: MainAxisSize.min,
    children: [
      Text(emoji, style: const TextStyle(fontSize: 16)),
      const SizedBox(height: 2),
      Text(value, style: const TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.bold), maxLines: 1),
      // ★ §4 : le libellé est ajusté à la largeur ALLOUÉE au lieu de la
      //   dépasser. `scaleDown` réduit la taille si nécessaire et laisse le
      //   texte INTÉGRAL ; aucune ellipse, donc aucune perte d'information.
      SizedBox(
        width: double.infinity,
        child: FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.center,
          child: Text(label, style: TextStyle(color: Colors.white.withValues(alpha: 0.55), fontSize: 14), maxLines: 1),
        ),
      ),
    ],
  );

  Widget _dividerV() => Container(width: 1, height: 38, color: const Color(0xFF2A4A6A));

  // ── ★ v9.89 / v10.68 : Journal IA — carte Accueil + Présence IA 🧠 ──────
  Widget _buildJournalIACard() {
    final rapports = IaMemoryService.instance.rapports;
    final ia       = IaPersonalityService.instance;

    // Dernier rapport dispo (ou null si aucune analyse)
    final dernierRapport = rapports.isNotEmpty ? rapports.first : null;

    // Texte d'aperçu : première ligne du journal ou message par défaut
    final String apercu;
    if (dernierRapport == null) {
      apercu = 'Pas encore de journal — lance une analyse journée dans l\'onglet IA Stats.';
    } else {
      final nbResultats = dernierRapport.nbAvecResultat;
      final taux        = dernierRapport.tauxGagnant.toStringAsFixed(0);
      if (nbResultats == 0) {
        apercu = 'Dernière entrée : pas encore de résultats officiels pour valider mes pronostics.';
      } else {
        apercu = 'Dernière entrée : $nbResultats course${nbResultats > 1 ? "s" : ""} analysée${nbResultats > 1 ? "s" : ""}, $taux% de réussite.';
      }
    }

    // ── ★ v10.68 : Présence IA — couleur glow selon importance ──────────
    final importance = _narratifAccueil?.importance ?? IaNarrativeImportance.faible;
    final bool iaDisponible = _narratifAccueilCharge
        && (_narratifAccueil?.message.trim().isNotEmpty ?? false);

    return GestureDetector(
      onTap: () => Navigator.push(
        context,
        MaterialPageRoute(builder: (_) => const IaJournalScreen()),
      ),
      child: Container(
        margin: const EdgeInsets.symmetric(horizontal: 16),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        decoration: BoxDecoration(
          gradient: const LinearGradient(
            colors: [Color(0xFF1A1A3A), Color(0xFF0D1B2A)],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: const Color(0xFF7C4DFF).withValues(alpha: 0.5)),
        ),
        child: Row(
          children: [
            // Avatar IA
            Container(
              width: 44, height: 44,
              decoration: BoxDecoration(
                color: const Color(0xFF7C4DFF).withValues(alpha: 0.15),
                shape: BoxShape.circle,
                border: Border.all(color: const Color(0xFF7C4DFF).withValues(alpha: 0.5)),
              ),
              child: Center(
                child: Text(ia.avatarEmoji, style: const TextStyle(fontSize: 22)),
              ),
            ),
            const SizedBox(width: 12),
            // Texte
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '📓 Journal de ${ia.prenom}',
                    style: const TextStyle(
                      color: Color(0xFF7C4DFF),
                      fontSize: 14,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    apercu,
                    style: TextStyle(
                      color: Colors.white.withValues(alpha: 0.70),
                      fontSize: 16,
                      height: 1.4,
                    ),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            // ── ★ v10.68 : Icône 🧠 avec glow breathing ─────────────────
            if (iaDisponible)
              _IaGlowIcon(
                importance: importance,
                onTap: _ouvrirBulleIA,
              )
            else
              const Icon(Icons.arrow_forward_ios, color: Color(0xFF7C4DFF), size: 14),
          ],
        ),
      ),
    );
  }

  // ── ★ v10.27 : Raccourci compact "Calendrier IA Stat" ───────────
  Widget _buildRaccourciCalendrier() {
    return GestureDetector(
      onTap: () {
        context.read<NavigationNotifier>().goTo(5); // IA Stats = index 5
        // ★ v10.37 fix : attendre que la page soit montée avant d'appeler
        // animateTo — le delayed(150ms) n'était pas fiable.
        // addPostFrameCallback garantit que le widget est rendu.
        WidgetsBinding.instance.addPostFrameCallback((_) {
          IaPerformanceScreen.ouvrirOngletCalendrier();
        });
      },
      child: Container(
        margin: const EdgeInsets.symmetric(horizontal: 16),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        decoration: BoxDecoration(
          color: const Color(0xFF111F30),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
              color: const Color(0xFF7C4DFF).withValues(alpha: 0.35)),
        ),
        child: Row(
          children: [
            Container(
              width: 32, height: 32,
              decoration: BoxDecoration(
                color: const Color(0xFF7C4DFF).withValues(alpha: 0.15),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: const Color(0xFF7C4DFF).withValues(alpha: 0.4)),
              ),
              child: const Center(
                child: Text('📅', style: TextStyle(fontSize: 16)),
              ),
            ),
            const SizedBox(width: 10),
            const Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Calendrier IA Stat',
                    style: TextStyle(
                      color: Color(0xFFB39DDB), // violet clair
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                      letterSpacing: 0.2,
                    ),
                  ),
                  SizedBox(height: 1),
                  Text(
                    'Historique de performance par journée',
                    style: TextStyle(
                      color: Colors.white38,
                      fontSize: 14,
                    ),
                  ),
                ],
              ),
            ),
            const Icon(Icons.chevron_right, color: Color(0xFF4CAF7D), size: 16),
          ],
        ),
      ),
    );
  }

  // ── ★ v10.23 : Bandeau dynamique Conseil IA ──────────────────────
  // ★ v10.63 — Bandeau Conseils IA : logique 3 états SANS FutureBuilder
  // Toutes les données viennent des getters synchrones d'AlertService
  // (mis à jour par recalculerCoursesConseilIA() à chaque refresh/retour).
  Widget _buildBandeauConseilIA() {
    final alertSvc = context.watch<AlertService>(); // rebuild auto sur notifyListeners()

    // ── Lire l'état depuis les getters synchrones ────────────────────
    final filtresActifs = alertSvc.conseilsFiltresActifs;
    final types         = alertSvc.conseilsFiltresTypesParis;
    final hippos        = alertSvc.conseilsFiltresHippodromes;
    final discs         = alertSvc.conseilsFiltresDisciplines;
    final confMin       = alertSvc.conseilsFiltresConfianceMin;

    final aucunCritere  = types.isEmpty && hippos.isEmpty &&
        discs.isEmpty && confMin <= 0;

    // Liste filtrée (état 3) ou liste totale (état 2)
    final coursesFiltrees   = alertSvc.coursesConseilIA;
    final totalCoursesIA    = alertSvc.toutesCoursesConseilIA.length;

    // Résumé des critères pour sous-titre (états 3 et 4)
    String criteresLabel = '';
    if (filtresActifs && !aucunCritere) {
      final parts = <String>[];
      if (types.isNotEmpty)  parts.add(types.take(2).join(' / '));
      if (confMin > 0)       parts.add('≥$confMin%');
      if (hippos.isNotEmpty) parts.add(hippos.take(2).join(' / '));
      if (discs.isNotEmpty)  parts.add(discs.take(2).join(' / '));
      criteresLabel = parts.join(' · ');
    }

    // ══════════════════════════════════════════════════════════════════
    // ÉTAT 1 — Bouton OFF
    // ══════════════════════════════════════════════════════════════════
    if (!filtresActifs) {
      return GestureDetector(
        onTap: () => context.read<NavigationNotifier>().goTo(1),
        child: Container(
          margin: const EdgeInsets.symmetric(horizontal: 16),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          decoration: BoxDecoration(
            color: const Color(0xFF111F30),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: Colors.white.withValues(alpha: 0.08)),
          ),
          child: Row(
            children: [
              const Text('⚙️', style: TextStyle(fontSize: 16)),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Filtres critères non activés',
                        style: TextStyle(
                            color: Colors.white.withValues(alpha: 0.45),
                            fontSize: 14,
                            fontWeight: FontWeight.w600)),
                    Text('Configure-les dans Conseils IA',
                        style: TextStyle(
                            color: Colors.white.withValues(alpha: 0.25),
                            fontSize: 13)),
                  ],
                ),
              ),
              const Text('Configurer →',
                  style: TextStyle(
                      color: Color(0xFF7C4DFF),
                      fontSize: 13,
                      fontWeight: FontWeight.bold)),
            ],
          ),
        ),
      );
    }

    // ══════════════════════════════════════════════════════════════════
    // ÉTAT 2 — Bouton ON + aucun critère → "Tous les conseils IA"
    // RÈGLE : ON sans critère ≠ "filtres non activés"
    // ══════════════════════════════════════════════════════════════════
    if (aucunCritere) {
      final nb = totalCoursesIA > 0 ? totalCoursesIA : coursesFiltrees.length;
      return GestureDetector(
        onTap: () => context.read<NavigationNotifier>().goTo(1),
        child: Container(
          margin: const EdgeInsets.symmetric(horizontal: 16),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
          decoration: BoxDecoration(
            gradient: LinearGradient(
              colors: [
                const Color(0xFF1A3A2A),
                const Color(0xFF0D2218),
              ],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
                color: const Color(0xFF4CAF7D).withValues(alpha: 0.6),
                width: 1.5),
            boxShadow: [
              BoxShadow(
                color: const Color(0xFF4CAF7D).withValues(alpha: 0.12),
                blurRadius: 8,
                offset: const Offset(0, 2),
              ),
            ],
          ),
          child: Row(
            children: [
              Container(
                width: 40, height: 40,
                decoration: BoxDecoration(
                  color: const Color(0xFF4CAF7D).withValues(alpha: 0.2),
                  shape: BoxShape.circle,
                  border: Border.all(
                      color: const Color(0xFF4CAF7D).withValues(alpha: 0.5)),
                ),
                child: const Center(
                  child: Icon(Icons.auto_awesome,
                      color: Color(0xFF4CAF7D), size: 20),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      nb > 0
                          ? '$nb courses IA disponibles'
                          : 'Courses IA disponibles',
                      style: const TextStyle(
                          color: Colors.white,
                          fontSize: 15,
                          fontWeight: FontWeight.bold),
                    ),
                    const SizedBox(height: 2),
                    const Text('Tous les conseils IA',
                        style: TextStyle(
                            color: Color(0xFF4CAF7D), fontSize: 13)),
                  ],
                ),
              ),
              const Icon(Icons.arrow_forward_ios,
                  color: Color(0xFF4CAF7D), size: 14),
            ],
          ),
        ),
      );
    }

    // ══════════════════════════════════════════════════════════════════
    // ÉTAT 3a — Bouton ON + critères + 0 résultat
    // ══════════════════════════════════════════════════════════════════
    if (coursesFiltrees.isEmpty) {
      return GestureDetector(
        onTap: () => context.read<NavigationNotifier>().goTo(1),
        child: Container(
          margin: const EdgeInsets.symmetric(horizontal: 16),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          decoration: BoxDecoration(
            color: const Color(0xFF111F30),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
                color: const Color(0xFFFF6D00).withValues(alpha: 0.3)),
          ),
          child: Row(
            children: [
              const Text('😶', style: TextStyle(fontSize: 16)),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('Aucune course actuelle dans tes critères',
                        style: TextStyle(
                            color: Colors.white60,
                            fontSize: 14,
                            fontWeight: FontWeight.w600)),
                    if (criteresLabel.isNotEmpty)
                      Text(criteresLabel,
                          style: TextStyle(
                              color: Colors.white.withValues(alpha: 0.3),
                              fontSize: 13),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis),
                  ],
                ),
              ),
              const Icon(Icons.chevron_right, color: Colors.white24, size: 16),
            ],
          ),
        ),
      );
    }

    // ══════════════════════════════════════════════════════════════════
    // ÉTAT 3b — Bouton ON + critères + X résultats ✅
    // ══════════════════════════════════════════════════════════════════
    final nb = coursesFiltrees.length;
    return GestureDetector(
      onTap: () => context.read<NavigationNotifier>().goTo(1),
      child: Container(
        margin: const EdgeInsets.symmetric(horizontal: 16),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
        decoration: BoxDecoration(
          gradient: const LinearGradient(
            colors: [Color(0xFF1A3A2A), Color(0xFF0D2218)],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
              color: const Color(0xFF4CAF7D).withValues(alpha: 0.6),
              width: 1.5),
          boxShadow: [
            BoxShadow(
              color: const Color(0xFF4CAF7D).withValues(alpha: 0.12),
              blurRadius: 8,
              offset: const Offset(0, 2),
            ),
          ],
        ),
        child: Row(
          children: [
            Container(
              width: 40, height: 40,
              decoration: BoxDecoration(
                color: const Color(0xFF4CAF7D).withValues(alpha: 0.2),
                shape: BoxShape.circle,
                border: Border.all(
                    color: const Color(0xFF4CAF7D).withValues(alpha: 0.5)),
              ),
              child: Center(
                child: Text('$nb',
                    style: const TextStyle(
                        color: Color(0xFF4CAF7D),
                        fontSize: 18,
                        fontWeight: FontWeight.bold)),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '🎯 $nb course${nb > 1 ? 's correspondent' : ' correspond'} à tes critères',
                    style: const TextStyle(
                        color: Colors.white,
                        fontSize: 15,
                        fontWeight: FontWeight.bold),
                  ),
                  if (criteresLabel.isNotEmpty) ...[
                    const SizedBox(height: 2),
                    Text(criteresLabel,
                        style: TextStyle(
                            color: const Color(0xFF4CAF7D).withValues(alpha: 0.8),
                            fontSize: 13),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis),
                  ],
                ],
              ),
            ),
            const Icon(Icons.arrow_forward_ios,
                color: Color(0xFF4CAF7D), size: 14),
          ],
        ),
      ),
    );
  }

  // ── ★ v10.69 : Helper — retrouve la ZtCourse correspondant à une sélection figée ──
  /// Cherche dans `_reunions` la course dont le courseKey correspond à [sel].
  /// Retourne null si introuvable (fallback → recalcul dynamique).
  ({ZtCourse? course, ZtReunion? reunion}) _trouverCourseFigee(
      SelectionWidgetPremiumDuJour sel) {
    try {
      for (final r in _reunions) {
        for (final c in r.courses) {
          final key = buildCourseKey(
            reunionCode: r.code,
            numCourse: c.numCourse,
            dateStr: c.dateStr,
          );
          if (key == sel.courseKey) return (course: c, reunion: r);
        }
      }
    } catch (_) {}
    return (course: null, reunion: null);
  }

  // ── Conseil IA ────────────────────────────────────────────────────
  Widget _buildConseilIA() {
    // ★ v10.69 : PRIORITÉ 1 — sélection figée du jour (si disponible et retrouvée)
    ZtCourse? courseFigee;
    ZtReunion? reunionFigee;
    if (_selectionsFigeesChargees) {
      final sel = _selectionsFigees['conseilJour'];
      if (sel != null && sel.estValide) {
        final found = _trouverCourseFigee(sel);
        courseFigee  = found.course;
        reunionFigee = found.reunion;
      }
    }

    final conseil = _conseilIACached;
    // Utiliser la course figée si retrouvée, sinon recalcul dynamique
    if (courseFigee == null && conseil.course == null) return const SizedBox();
    final course = courseFigee ?? conseil.course!;
    final reunion = reunionFigee ?? conseil.reunion;
    // ★ CORRECTION BLOC 3 / LOT 3 — A02 (divergence en-tête / classement).
    //
    //   DÉFAUT MESURÉ (témoin A02-3, avant correction) : l'en-tête de la carte
    //   (« titre » + « réunion ») venait de la course FIGÉE `course`
    //   (`courseFigee ?? conseil.course!`), tandis que le classement venait du
    //   calcul DYNAMIQUE `conseil.top3` — c'est-à-dire du top 3 de la course
    //   `conseil.course`, qui peut être une AUTRE course que `course`.
    //   Mesure : sélection figée R1C1 « PRIX A02 FIGEE » (chevaux 1,2) vs
    //   calcul dynamique R2C1 « PRIX A02 DYNAMIQUE » (chevaux 8,9) ⇒ la carte
    //   affichait le titre et la réunion de A avec le classement de B :
    //     titreFige=true titreDyn=false lieuFige=true lieuDyn=false
    //     classeAvecChevauxFiges=false classeAvecChevauxDyn=true
    //
    //   CORRECTIF : le classement est dérivé de la course EFFECTIVEMENT
    //   AFFICHÉE, par le même accesseur que le calcul dynamique
    //   (`partantsParRangIA`, qui exclut les hors-course). Ainsi titre,
    //   réunion, classement et navigation désignent une seule et même course.
    //
    //   La sélection HISTORIQUE figée n'est pas réécrite : `_selectionsFigees`
    //   conserve ses numéros et son type de pari tels qu'enregistrés ; seule
    //   la source du classement affiché change. Aucune formule, aucun seuil,
    //   aucune capture historique n'est modifié.
    final top3 = course.partantsParRangIA.take(3).toList();
    final lieu = reunion?.lieu ?? '';
    // ── Statut course : terminée si l'heure de départ est passée ──
    final courseTerminee = course.heureDateTime.isBefore(DateTime.now());
    // ★ v10.61 — Streak conseilJour à la date du widget
    final PremiumStreak streakConseil = streakPourSource(
      sourceWidget: 'conseilJour',
      dateReference: DateTime.now(),
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _sectionTitle('🤖 Conseil IA du Jour'),
        Container(
          margin: const EdgeInsets.symmetric(horizontal: 16),
          decoration: BoxDecoration(
            gradient: const LinearGradient(
              colors: [Color(0xFF1A1A3A), Color(0xFF0D1B2A)],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: const Color(0xFF7C4DFF).withValues(alpha: 0.6)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // En-tête course
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                decoration: BoxDecoration(
                  color: const Color(0xFF7C4DFF).withValues(alpha: 0.15),
                  borderRadius: const BorderRadius.vertical(top: Radius.circular(16)),
                ),
                child: Row(
                  children: [
                    Text(course.typeIcon, style: const TextStyle(fontSize: 22)),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              if (course.isQuinte)
                                Container(
                                  margin: const EdgeInsets.only(right: 6),
                                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                  decoration: BoxDecoration(
                                    color: const Color(0xFFFFD700).withValues(alpha: 0.2),
                                    borderRadius: BorderRadius.circular(4),
                                    border: Border.all(color: const Color(0xFFFFD700)),
                                  ),
                                  child: const Text('QUINTÉ+', style: TextStyle(color: Color(0xFFFFD700), fontSize: 14, fontWeight: FontWeight.bold)),
                                ),
                              Expanded(
                                child: Text(course.nom,
                                    style: const TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.bold),
                                    maxLines: 1, overflow: TextOverflow.ellipsis),
                              ),
                            ],
                          ),
                          Text(
                            '$lieu • ${course.distanceAffichee} • ${course.prix}',
                            style: TextStyle(color: Colors.white.withValues(alpha: 0.6), fontSize: 14),
                          ),
                        ],
                      ),
                    ),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            // ★ v9.5 : Bouton favori Conseil IA
                            if (reunion != null)
                              FavoriButton(
                                numR:      int.tryParse(reunion.code.replaceAll('R', '')) ?? 1,
                                numC:      course.numCourse,
                                nomCourse: course.nom,
                                hippodrome: lieu,
                                scoreIA:   course.confianceIA,
                                heure:     course.heure,
                                distance:  course.distance,
                                prix:      course.prix,
                                size: 24,
                              ),
                            Text(
                              course.heure,
                              style: TextStyle(
                                color: courseTerminee ? Colors.white38 : const Color(0xFF4CAF7D),
                                fontSize: 16,
                                fontWeight: FontWeight.bold,
                                decoration: courseTerminee ? TextDecoration.lineThrough : null,
                              ),
                            ),
                          ],
                        ),
                        // ── Badge Terminée / Départ ──
                        if (courseTerminee)
                          Container(
                            margin: const EdgeInsets.only(top: 2),
                            padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                            decoration: BoxDecoration(
                              color: const Color(0xFFEF5350).withValues(alpha: 0.15),
                              borderRadius: BorderRadius.circular(6),
                              border: Border.all(color: const Color(0xFFEF5350).withValues(alpha: 0.5)),
                            ),
                            child: const Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(Icons.flag, color: Color(0xFFEF5350), size: 11),
                                SizedBox(width: 3),
                                Text('Terminée',
                                    style: TextStyle(color: Color(0xFFEF5350),
                                        fontSize: 14, fontWeight: FontWeight.bold)),
                              ],
                            ),
                          )
                        else
                          const Text('Départ', style: TextStyle(color: Colors.white38, fontSize: 14)),
                      ],
                    ),
                  ],
                ),
              ),

              // ── Bannière "Course terminée" si l'heure est passée ──
              if (courseTerminee)
                Container(
                  width: double.infinity,
                  margin: const EdgeInsets.symmetric(horizontal: 12),
                  padding: const EdgeInsets.symmetric(vertical: 10),
                  decoration: BoxDecoration(
                    color: const Color(0xFF1A1A2E),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: Colors.white12),
                  ),
                  child: const Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(Icons.flag, color: Colors.white38, size: 16),
                      SizedBox(width: 8),
                      Text('Course terminée — Paris fermés',
                          style: TextStyle(color: Colors.white38, fontSize: 15,
                              fontWeight: FontWeight.bold)),
                    ],
                  ),
                ),

              // Sélection IA
              Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                          decoration: BoxDecoration(
                            color: const Color(0xFF7C4DFF).withValues(alpha: 0.2),
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: const Text('🧠 SÉLECTION IA', style: TextStyle(color: Color(0xFF7C4DFF), fontSize: 15, fontWeight: FontWeight.bold)),
                        ),
                        const Spacer(),
                        // Badge confiance globale de la course
                        _confianceBadgeHome(course.confianceIA),
                      ],
                    ),
                    // ★ v10.61 — Phrase série premium conseilJour (si streak ≥ 2)
                    buildPremiumStreakPhrase(streak: streakConseil),
                    const SizedBox(height: 8),
                    // Ligne PMU si cotes disponibles
                    if (course.pronosticPMU.isNotEmpty) ...[
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                        decoration: BoxDecoration(
                          color: const Color(0xFFFFD700).withValues(alpha: 0.08),
                          borderRadius: BorderRadius.circular(6),
                          border: Border.all(color: const Color(0xFFFFD700).withValues(alpha: 0.3)),
                        ),
                        child: Wrap(
                          spacing: 5,
                          runSpacing: 4,
                          children: [
                            const Text('🏇 PMU : ', style: TextStyle(color: Color(0xFFFFD700), fontSize: 14, fontWeight: FontWeight.bold)),
                            ...course.pronosticPMU.take(4).map((n) =>
                              Text('N°$n', style: const TextStyle(color: Colors.white70, fontSize: 14, fontWeight: FontWeight.w600))
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 8),
                    ],
                    const SizedBox(height: 4),
                    ...top3.asMap().entries.map((e) {
                      final i = e.key;
                      final p = e.value;
                      final medals = ['🥇', '🥈', '🥉'];
                      final colors = [const Color(0xFFFFD700), const Color(0xFFC0C0C0), const Color(0xFFCD7F32)];
                      return Container(
                        margin: const EdgeInsets.only(bottom: 8),
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: colors[i].withValues(alpha: 0.07),
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(color: colors[i].withValues(alpha: 0.25)),
                        ),
                        child: Row(
                          children: [
                            Text(medals[i], style: const TextStyle(fontSize: 18)),
                            const SizedBox(width: 8),
                            Container(
                              width: 28, height: 28,
                              decoration: BoxDecoration(
                                color: colors[i].withValues(alpha: 0.2),
                                shape: BoxShape.circle,
                              ),
                              child: Center(
                                child: Text(p.numero, style: TextStyle(color: colors[i], fontSize: 14, fontWeight: FontWeight.bold)),
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(p.nom, style: const TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.w600)),
                                  if (p.driver.isNotEmpty)
                                    Text(p.driver, style: TextStyle(color: Colors.white.withValues(alpha: 0.5), fontSize: 14)),
                                ],
                              ),
                            ),
                            Column(
                              crossAxisAlignment: CrossAxisAlignment.end,
                              children: [
                                _iaBadge(p.scoreIA),
                                if (p.cote.isNotEmpty && p.cote != '?')
                                  Text('Cote: ${p.cote}', style: const TextStyle(color: Colors.white38, fontSize: 14)),
                                const SizedBox(height: 4),
                                // ★ v9.80 : Bouton Fiche cheval
                                GestureDetector(
                                  onTap: () => Navigator.push(context, MaterialPageRoute(
                                    builder: (_) => FicheChevalScreen(partant: p, courseActuelle: course),
                                  )),
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                                    decoration: BoxDecoration(
                                      color: colors[i].withValues(alpha: 0.12),
                                      borderRadius: BorderRadius.circular(6),
                                      border: Border.all(color: colors[i].withValues(alpha: 0.35)),
                                    ),
                                    child: Text('Fiche', style: TextStyle(color: colors[i], fontSize: 14, fontWeight: FontWeight.bold)),
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      );
                    }),
                    if (top3.isNotEmpty) ...[
                      const SizedBox(height: 8),
                      Container(
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: const Color(0xFF7C4DFF).withValues(alpha: 0.08),
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(color: const Color(0xFF7C4DFF).withValues(alpha: 0.2)),
                        ),
                        child: Row(
                          children: [
                            const Icon(Icons.auto_awesome, color: Color(0xFF7C4DFF), size: 14),
                            const SizedBox(width: 6),
                            Expanded(
                              child: Text(
                                top3.first.explicationIA.isNotEmpty
                                    ? top3.first.explicationIA
                                    : '${top3.first.nom} est notre favori IA pour cette course.',
                                style: const TextStyle(color: Colors.white70, fontSize: 14),
                              ),
                            ),
                          ],
                        ),
                      ),
                      // ★ v9.87 : Phrase IA non-binaire + calibration hippodrome
                      const SizedBox(height: 6),
                      IaSpeechWidget(
                        score:     top3.first.scoreIA,
                        nomCheval: top3.first.nom,
                        hippodrome: lieu,
                      ),
                    ],
                    // ★ CHANTIER 56 / LOT 3 / É9 — LES DEUX PRONOSTICS.
                    //
                    //   Le Conseil IA du Jour présentait jusqu'ici le SEUL
                    //   pronostic IA initial (les `top3` ci-dessus). Le second
                    //   pronostic — IA + PMU, avec ses auras et son verrou
                    //   T−10 — est désormais présenté au même endroit, dans le
                    //   format compact, et pour la MÊME course.
                    //
                    //   ⚠️ Aucune donnée n'est recalculée ici : le composant
                    //      lit la source commune (`SourceProjections`), qui
                    //      partage le classement complet entre tous les écrans.
                    //   ⚠️ Le TOP3 historique ci-dessus est INCHANGÉ : il reste
                    //      le pronostic IA initial calculé par le moteur, et
                    //      §31 exige de le préserver.
                    const SizedBox(height: 6),
                    if (reunion != null)
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 10),
                        child: Container(
                          padding: const EdgeInsets.all(10),
                          decoration: BoxDecoration(
                            color: const Color(0xFF7C4DFF)
                                .withValues(alpha: 0.08),
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(
                              color: const Color(0xFF7C4DFF)
                                  .withValues(alpha: 0.25),
                            ),
                          ),
                          child: LigneDoubleCompacte(
                            course: course,
                            reunion: reunion,
                            // Comparaison indépendante du TOP3 de l'aperçu :
                            // cinq rangs pour observer les mouvements.
                            nombreAffiche: 5,
                          ),
                        ),
                      ),
                    // Arrivée réelle PMU
                    Builder(builder: (_) {
                      final isTerminee = course.heureDateTime
                          .isBefore(DateTime.now().subtract(const Duration(minutes: 90)));
                      final courseKey = reunion != null
                          ? buildCourseKey(
                              reunionCode: reunion.code,
                              numCourse: course.numCourse,
                              dateStr: course.dateStr,
                            )
                          : '';
                      if (courseKey.isEmpty) return const SizedBox();
                      return Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: ArriveReelleWidget(
                          courseKey: courseKey,
                          isTerminee: isTerminee,
                          heureDepart: course.heureDateTime, // ★ v9.6
                          selectionIA: course.partantsParRangIA
                              .take(5)
                              .map((p) => p.numero)
                              .toList(),
                        ),
                      );
                    }),
                    const SizedBox(height: 10),
                    SizedBox(
                      width: double.infinity,
                      child: OutlinedButton.icon(
                        onPressed: () => _ouvrirCourse(course, reunion),
                        icon: const Icon(Icons.analytics, size: 14),
                        label: const Text('Voir l\'analyse complète', style: TextStyle(fontSize: 14)),
                        style: OutlinedButton.styleFrom(
                          foregroundColor: courseTerminee ? Colors.white38 : const Color(0xFF7C4DFF),
                          side: BorderSide(color: courseTerminee ? Colors.white12 : const Color(0xFF7C4DFF)),
                          padding: const EdgeInsets.symmetric(vertical: 8),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  // ── Meilleur Pari ─────────────────────────────────────────────────
  // ★ v10.71 : PRIORITÉ ABSOLUE — sélection figée du jour (si valide).
  // Affiche DIRECTEMENT les données stockées sans chercher la course dans _reunions.
  // Fallback vers recalcul dynamique UNIQUEMENT si sélection absente/invalide.
  Widget _buildMeilleurPari() {
    // ★ v10.71 : PRIORITÉ 1 — sélection figée complète
    if (_selectionsFigeesChargees) {
      final sel = _selectionsFigees['meilleurPari'];
      if (sel != null && sel.estValide) {
        debugPrint('[WIDGET_FIGE] meilleurPari → source=figée'
            ' | nomCourse=${sel.nomCourse}'
            ' | typePari=${sel.typePari}'
            ' | numeros=${sel.numeros}'
            ' | heure=${sel.heure}');
        return _buildMeilleurPariDepuisSelectionFigee(sel);
      }
    }

    // ★ v10.71 : FALLBACK — recalcul dynamique uniquement si pas de sélection figée
    final pari = _meilleurPariCached;
    if (pari.course == null || pari.cheval == null) {
      debugPrint('[WIDGET_HOME] meilleurPari → aucune sélection figée ET aucun recalcul → SizedBox');
      return const SizedBox();
    }
    debugPrint('[WIDGET_HOME] meilleurPari → source=recalcul dynamique (pas de sélection figée)');

    final course  = pari.course!;
    final cheval  = pari.cheval!;
    final reunion = pari.reunion;
    final lieu    = reunion?.lieu ?? '';

    // ★ v10.55 : typePari réel + numéros complets via helper centralisé
    final (:tp, :nums) = typePariEtNumerosPourCourse(course);

    // ★ BLOC 3 / LOT 3 — A18 : PLUS DE REPLI ARTIFICIEL VERS « Simple Gagnant ».
    //
    //   DÉFAUT MESURÉ AVANT CORRECTIF : `tp.isEmpty ? 'Simple Gagnant' : tp`
    //   fabriquait un type de pari quand la décision commune était une
    //   ABSTENTION (`''` avant l'alignement de `premium_utils`, aujourd'hui
    //   « À surveiller »). Un widget d'accueil annonçait alors un pari jouable
    //   que la cascade n'avait JAMAIS recommandé.
    //
    //   La décision est désormais EMPLOYÉE TELLE QUELLE : le libellé d'abstention
    //   est affiché comme tel, et AUCUN numéro n'est proposé (`nums` est vide
    //   par construction dans ce cas — cf. `typePariEtNumerosPourCourse`).
    final bool estAbstention = tp.isEmpty || tp == 'À surveiller';
    final String typePari    = estAbstention ? 'À surveiller' : tp;
    final List<String> numeros = estAbstention ? const <String>[] : nums;
    final emoji              = estAbstention ? '👁️' : emojiPourTypePari(typePari);

    // ★ v10.61 — Streak meilleurPari à la date du widget
    final PremiumStreak streakMeilleurPari = streakPourSource(
      sourceWidget: 'meilleurPari',
      dateReference: DateTime.now(),
    );

    // Confiance
    // ★ A06 : catégorie issue de la source unique (aucun seuil recopié).
    final confianceCourse = course.confianceIA;
    final double mesureConfiance =
        confianceCourse > 0 ? confianceCourse : cheval.scoreIA;
    final CategorieConfiance? categorieConfiance =
        categoriePourMesure(mesureConfiance);
    final confianceColor =
        categorieConfiance?.couleur ?? const Color(0xFFFF1744);
    final confianceLabel = categorieConfiance?.libelle ?? 'FAIBLE';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _sectionTitle('⭐ Meilleur Pari du Jour'),
        Container(
          margin: const EdgeInsets.symmetric(horizontal: 16),
          decoration: BoxDecoration(
            gradient: LinearGradient(
              colors: [
                const Color(0xFFFFD700).withValues(alpha: 0.12),
                const Color(0xFF0D1B2A),
              ],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: const Color(0xFFFFD700).withValues(alpha: 0.5)),
          ),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // ── Ligne 1 : badge type pari + heure ──────
                Row(children: [
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                    decoration: BoxDecoration(
                      color: const Color(0xFFFFD700).withValues(alpha: 0.2),
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: const Color(0xFFFFD700).withValues(alpha: 0.6)),
                    ),
                    child: Row(mainAxisSize: MainAxisSize.min, children: [
                      Text(emoji, style: const TextStyle(fontSize: 14)),
                      const SizedBox(width: 5),
                      Text(typePari,
                          style: const TextStyle(
                              color: Color(0xFFFFD700), fontSize: 13, fontWeight: FontWeight.bold)),
                    ]),
                  ),
                  const Spacer(),
                  if (reunion != null)
                    FavoriButton(
                      numR:       int.tryParse(reunion.code.replaceAll('R', '')) ?? 1,
                      numC:       course.numCourse,
                      nomCourse:  course.nom,
                      hippodrome: lieu,
                      scoreIA:    cheval.scoreIA,
                      heure:      course.heure,
                      distance:   course.distance,
                      prix:       course.prix,
                      size: 22,
                    ),
                  Text(course.heure,
                      style: const TextStyle(
                          color: Color(0xFF4CAF7D), fontSize: 14, fontWeight: FontWeight.bold)),
                ]),
                // ★ v10.61 — Phrase série premium meilleurPari (si streak ≥ 2)
                buildPremiumStreakPhrase(streak: streakMeilleurPari),
                const SizedBox(height: 14),

                // ── Bloc numéros du pari : adapté au type ───────────
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                  decoration: BoxDecoration(
                    color: Colors.black.withValues(alpha: 0.3),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                        color: const Color(0xFFFFD700).withValues(alpha: 0.25)),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // Numéros en gros
                      Wrap(
                        spacing: 8,
                        runSpacing: 6,
                        children: numeros.map((numero) {
                          final isFirst = numero == numeros.first;
                          return Container(
                            width: 44, height: 44,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              gradient: isFirst
                                  ? const LinearGradient(
                                      colors: [Color(0xFFFFD700), Color(0xFFFFA000)])
                                  : null,
                              color: isFirst ? null
                                  : const Color(0xFFFFD700).withValues(alpha: 0.15),
                              border: Border.all(
                                color: const Color(0xFFFFD700).withValues(
                                    alpha: isFirst ? 0.0 : 0.4)),
                            ),
                            child: Center(
                              child: Text(numero,
                                  style: TextStyle(
                                    color: isFirst ? Colors.black : const Color(0xFFFFD700),
                                    fontSize: 16,
                                    fontWeight: FontWeight.bold,
                                  )),
                            ),
                          );
                        }).toList(),
                      ),
                      const SizedBox(height: 8),
                      // Cheval principal (nom + driver)
                      Text(cheval.nom,
                          style: const TextStyle(
                              color: Colors.white, fontSize: 15, fontWeight: FontWeight.bold),
                          maxLines: 1, overflow: TextOverflow.ellipsis),
                      if (cheval.driver.isNotEmpty)
                        Text(cheval.driver,
                            style: TextStyle(
                                color: Colors.white.withValues(alpha: 0.5), fontSize: 13),
                            maxLines: 1, overflow: TextOverflow.ellipsis),
                      const SizedBox(height: 4),
                      Text('${course.nom} • $lieu',
                          style: const TextStyle(color: Colors.white38, fontSize: 13),
                          maxLines: 1, overflow: TextOverflow.ellipsis),
                    ],
                  ),
                ),
                const SizedBox(height: 12),

                // ── Métriques ────────────────────────────────────────
                Row(children: [
                  _metrique('Score IA', '${cheval.scoreIA.round()}/100', confianceColor),
                  const SizedBox(width: 10),
                  _metrique('Confiance', confianceLabel, confianceColor),
                  const SizedBox(width: 10),
                  if (numeros.length > 1)
                    _metrique('Chevaux', '${numeros.length}', Colors.white54),
                  if (numeros.length == 1 && cheval.cote.isNotEmpty && cheval.cote != '?')
                    _metrique('Cote', '×${cheval.cote}', Colors.white70),
                ]),

                if (cheval.explicationIA.isNotEmpty) ...[
                  const SizedBox(height: 10),
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.04),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(cheval.explicationIA,
                        style: const TextStyle(
                            color: Colors.white70, fontSize: 13, height: 1.4)),
                  ),
                ],

                const SizedBox(height: 12),
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton.icon(
                    onPressed: () => _ouvrirCourse(course, reunion),
                    icon: const Icon(Icons.bar_chart, size: 16),
                    label: const Text('Voir la course complète'),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFFFFD700),
                      foregroundColor: Colors.black,
                      padding: const EdgeInsets.symmetric(vertical: 10),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  /// ★ BLOC 3 / LOT 3 — A03 : LA COULEUR D'UNE MÉDAILLE, dérivée de l'ÉTAT.
  ///
  /// Une seule source pour le texte ET le fond du badge : aucune des deux ne
  /// dépend plus des mots ou de l'emoji du libellé. Changer « 🥇 Gagnant
  /// ordre » en « ✅ Bien joué » ne change donc plus la couleur.
  ///
  /// Les trois teintes sont celles qui existaient avant ce correctif, à
  /// l'identique : ✅ vert `0xFF4CAF7D`, 🟡 ambre `0xFFFFD700`, sinon rouge
  /// `0xFFEF5350`. Aucune nouvelle couleur n'est introduite.
  Color _couleurMedaille(MedailleResultat medaille) {
    switch (medaille) {
      case MedailleResultat.ordre:
      case MedailleResultat.desordre:
        return const Color(0xFF4CAF7D);
      case MedailleResultat.quasi:
        return const Color(0xFFFFD700);
      case MedailleResultat.perdu:
        return const Color(0xFFEF5350);
      case MedailleResultat.absent:
        //   Aucun résultat établi : aucune couleur de succès ni d'échec n'est
        //   affirmée. Le badge n'est de toute façon pas rendu (`labelResultat`
        //   reste nul), ce retour n'est qu'un repli neutre.
        return const Color(0xFF9E9E9E);
    }
  }

  // ── ★ v10.75 : Widget Meilleur Pari VIVANT ────────────────────────────────
  // Règle fondamentale : on fige la SÉLECTION IA (numeros, typePari, score).
  // On HYDRATE toujours depuis la course vivante : arrivée PMU, statut, clic.
  // On ne rend JAMAIS le widget non-cliquable ni mort.
  Widget _buildMeilleurPariDepuisSelectionFigee(SelectionWidgetPremiumDuJour s) {
    // ── Données figées (immuables) ──
    final typePari = s.typePari;
    final numeros  = s.numeros;
    final emoji    = emojiPourTypePari(typePari);
    final nomCours = s.nomCourse ?? '';
    final hippo    = s.hippodrome ?? '';
    final heure    = s.heure ?? '';
    final chevalN  = s.chevalNom ?? '';
    final score    = s.score ?? 0.0;

    // ── Hydratation vivante : chercher la course dans _reunions ──
    final found       = _trouverCourseFigee(s);
    final courseViv   = found.course;
    final reunionViv  = found.reunion;

    // Statut vivant : terminée si heure passée (depuis la course si dispo, sinon heure figée)
    final now = DateTime.now();
    final courseTerminee = courseViv != null
        ? courseViv.heureDateTime.isBefore(now)
        : (heure.isNotEmpty
            ? _parseHeureTerminee(heure, now)
            : false);

    // Arrivée PMU vivante : si la course a un résultat dans les pronostics IA
    List<String>? arriveePMU;
    String? labelResultat;
    //   ★ A03 — LA MÉDAILLE EST UN ÉTAT TYPÉ, PAS UN PRÉFIXE TEXTUEL.
    //
    //   Le rendu déduisait la couleur du badge de `lbl.startsWith('✅')`, alors
    //   que les médailles produites ici sont « 🥇 Gagnant ordre » et
    //   « 🥈 Gagnant désordre » : un pari GAGNANT s'affichait donc en ROUGE, et
    //   changer un mot du libellé changeait la couleur. La médaille est
    //   désormais portée par `MedailleResultat`, dérivée des seuls états métier
    //   de l'évaluateur (`estGagnant`, `ordreExact`, `estQuasi`).
    //   Aucune règle d'évaluation n'est modifiée : le texte reste celui
    //   d'avant, seul le chemin qui décide de sa couleur change.
    MedailleResultat medailleResultat = MedailleResultat.absent;
    if (courseViv != null || s.courseKey.isNotEmpty) {
      final keyRecherche = s.courseKey;
      final pronostics   = IaMemoryService.instance.pronostics;
      for (final p in pronostics) {
        if (p.courseKey == keyRecherche && p.arriveeReelle != null) {
          arriveePMU = p.arriveeReelle!.map((e) => e.toString()).toList();
          // ★ v10.76 : évaluateur unifié — reconnaît ordre, désordre, quasi
          if (arriveePMU.isNotEmpty && numeros.isNotEmpty && typePari.isNotEmpty) {
            try {
              final eval = evaluerPariOrdreDesordre(
                typePari:           typePari,
                predictionIA:       numeros,
                arriveePMUComplete: arriveePMU,
              );
              //   ★ A03 : l'état typé D'ABORD, le libellé ensuite — jamais
              //     l'inverse. Le texte ci-dessous est identique à l'ancien.
              medailleResultat = eval.medaille;
              switch (medailleResultat) {
                case MedailleResultat.ordre:
                  labelResultat = '🥇 Gagnant ordre';
                case MedailleResultat.desordre:
                  labelResultat = '🥈 Gagnant désordre';
                case MedailleResultat.quasi:
                  labelResultat =
                      '🟡 Quasi (${eval.nbTrouves}/${eval.nbRequis})';
                case MedailleResultat.perdu:
                  labelResultat = eval.nbTrouves > 0
                      ? '🟠 ${eval.nbTrouves}/${eval.nbRequis} trouvés'
                      : '❌ Perdant';
                case MedailleResultat.absent:
                  medailleResultat = MedailleResultat.absent;
              }
            } catch (_) {}
          }
          break;
        }
      }
    }

    // ★ A06 : même source unique que le Meilleur Pari — la couleur et le
    //   libellé de la confiance ne peuvent plus diverger entre les deux cartes.
    final CategorieConfiance categorieConfiance =
        categoriePourMesure(score) ?? CategorieConfiance.faible;
    final confianceColor = categorieConfiance.couleur;
    final confianceLabel = categorieConfiance.libelle;

    final PremiumStreak streakMeilleurPari = streakPourSource(
      sourceWidget: 'meilleurPari',
      dateReference: DateTime.now(),
    );

    // ── Callback clic : navigation vers la course si disponible ──
    VoidCallback? onTap;
    if (courseViv != null) {
      onTap = () => _ouvrirCourse(courseViv, reunionViv);
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _sectionTitle('⭐ Meilleur Pari du Jour'),
        Container(
          margin: const EdgeInsets.symmetric(horizontal: 16),
          child: Material(
            color: Colors.transparent,
            child: InkWell(
              onTap: onTap,
              borderRadius: BorderRadius.circular(16),
              child: Ink(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: [
                      const Color(0xFFFFD700).withValues(alpha: 0.12),
                      const Color(0xFF0D1B2A),
                    ],
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  ),
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: const Color(0xFFFFD700).withValues(alpha: 0.5)),
                ),
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // ── Ligne 1 : badge type pari + heure + statut ──────
                      Row(children: [
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                          decoration: BoxDecoration(
                            color: const Color(0xFFFFD700).withValues(alpha: 0.2),
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(color: const Color(0xFFFFD700).withValues(alpha: 0.6)),
                          ),
                          child: Row(mainAxisSize: MainAxisSize.min, children: [
                            Text(emoji, style: const TextStyle(fontSize: 14)),
                            const SizedBox(width: 5),
                            Text(typePari,
                                style: const TextStyle(
                                    color: Color(0xFFFFD700), fontSize: 13, fontWeight: FontWeight.bold)),
                          ]),
                        ),
                        const Spacer(),
                        // Badge résultat PMU (hydraté dynamiquement)
                        if (labelResultat case final lbl?) ...[
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                            decoration: BoxDecoration(
                              // ★ A03 : la couleur du fond suit la MÉDAILLE
                              //   typée, jamais le préfixe du libellé.
                              color: _couleurMedaille(medailleResultat)
                                  .withValues(alpha: 0.16),
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Text(lbl,
                                style: TextStyle(
                                  color: _couleurMedaille(medailleResultat),
                                  fontSize: 12,
                                  fontWeight: FontWeight.w700,
                                )),
                          ),
                          const SizedBox(width: 6),
                        ],
                        // Badge figé discret
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                          decoration: BoxDecoration(
                            color: const Color(0xFF4CAF7D).withValues(alpha: 0.08),
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: const Row(mainAxisSize: MainAxisSize.min, children: [
                            Icon(Icons.lock_outline, color: Color(0xFF4CAF7D), size: 10),
                            SizedBox(width: 2),
                            Text('Figé', style: TextStyle(color: Color(0xFF4CAF7D), fontSize: 10, fontWeight: FontWeight.w600)),
                          ]),
                        ),
                        const SizedBox(width: 8),
                        if (heure.isNotEmpty)
                          Text(
                            courseTerminee ? 'Terminée' : heure,
                            style: TextStyle(
                              color: courseTerminee ? Colors.white38 : const Color(0xFF4CAF7D),
                              fontSize: 14,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                      ]),
                      // ★ v10.61 — Phrase série premium meilleurPari (si streak ≥ 2)
                      buildPremiumStreakPhrase(streak: streakMeilleurPari),
                      const SizedBox(height: 14),

                      // ── Bloc numéros ──────────────────────────────────────
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                        decoration: BoxDecoration(
                          color: Colors.black.withValues(alpha: 0.3),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                              color: const Color(0xFFFFD700).withValues(alpha: 0.25)),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Wrap(
                              spacing: 8,
                              runSpacing: 6,
                              children: numeros.map((numero) {
                                final isFirst = numero == numeros.first;
                                return Container(
                                  width: 44, height: 44,
                                  decoration: BoxDecoration(
                                    shape: BoxShape.circle,
                                    gradient: isFirst
                                        ? const LinearGradient(
                                            colors: [Color(0xFFFFD700), Color(0xFFFFA000)])
                                        : null,
                                    color: isFirst ? null
                                        : const Color(0xFFFFD700).withValues(alpha: 0.15),
                                    border: Border.all(
                                      color: const Color(0xFFFFD700).withValues(
                                          alpha: isFirst ? 0.0 : 0.4)),
                                  ),
                                  child: Center(
                                    child: Text(numero,
                                        style: TextStyle(
                                          color: isFirst ? Colors.black : const Color(0xFFFFD700),
                                          fontSize: 16,
                                          fontWeight: FontWeight.bold,
                                        )),
                                  ),
                                );
                              }).toList(),
                            ),
                            const SizedBox(height: 8),
                            if (chevalN.isNotEmpty)
                              Text(chevalN,
                                  style: const TextStyle(
                                      color: Colors.white, fontSize: 15, fontWeight: FontWeight.bold),
                                  maxLines: 1, overflow: TextOverflow.ellipsis),
                            const SizedBox(height: 4),
                            if (nomCours.isNotEmpty || hippo.isNotEmpty)
                              Text('$nomCours${hippo.isNotEmpty ? " • $hippo" : ""}',
                                  style: const TextStyle(color: Colors.white38, fontSize: 13),
                                  maxLines: 1, overflow: TextOverflow.ellipsis),
                          ],
                        ),
                      ),
                      const SizedBox(height: 10),

                      // ── Arrivée PMU (hydratée dynamiquement) ─────────────
                      if (arriveePMU case final pmu? when pmu.isNotEmpty) ...[  // ★ v10.75
                        Container(
                          width: double.infinity,
                          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                          decoration: BoxDecoration(
                            color: const Color(0xFF4CAF7D).withValues(alpha: 0.08),
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(color: const Color(0xFF4CAF7D).withValues(alpha: 0.3)),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text('Arrivée réelle PMU :',
                                  style: TextStyle(color: Colors.white38, fontSize: 12)),
                              const SizedBox(height: 3),
                              Text(
                                pmu.map((n) => 'N°$n').join(' - '),
                                style: const TextStyle(
                                    color: Color(0xFF66BB6A), fontSize: 14, fontWeight: FontWeight.w800),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 10),
                      ],

                      // ── Métriques ───────────────────────────────────────
                      Row(children: [
                        _metrique('Score IA', '${score.round()}/100', confianceColor),
                        const SizedBox(width: 10),
                        _metrique('Confiance', confianceLabel, confianceColor),
                        const SizedBox(width: 10),
                        if (numeros.length > 1)
                          _metrique('Chevaux', '${numeros.length}', Colors.white54),
                      ]),

                      // ── Bouton analyse si course vivante disponible ──────
                      if (courseViv != null) ...[
                        const SizedBox(height: 12),
                        SizedBox(
                          width: double.infinity,
                          child: ElevatedButton.icon(
                            onPressed: () => _ouvrirCourse(courseViv, reunionViv),
                            icon: const Icon(Icons.bar_chart, size: 16),
                            label: const Text('Voir la course complète'),
                            style: ElevatedButton.styleFrom(
                              backgroundColor: const Color(0xFFFFD700),
                              foregroundColor: Colors.black,
                              padding: const EdgeInsets.symmetric(vertical: 10),
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }

  /// Détermine si une heure "HH:mm" est passée par rapport à [now].
  bool _parseHeureTerminee(String heure, DateTime now) {
    try {
      final parts = heure.split(':');
      if (parts.length < 2) return false;
      final h = int.parse(parts[0]);
      final m = int.parse(parts[1]);
      final dt = DateTime(now.year, now.month, now.day, h, m);
      return dt.isBefore(now);
    } catch (_) {
      return false;
    }
  }

  Widget _metrique(String label, String value, Color color) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
    decoration: BoxDecoration(
      color: color.withValues(alpha: 0.1),
      borderRadius: BorderRadius.circular(8),
      border: Border.all(color: color.withValues(alpha: 0.3)),
    ),
    child: Column(
      children: [
        Text(value, style: TextStyle(color: color, fontSize: 15, fontWeight: FontWeight.bold)),
        Text(label, style: const TextStyle(color: Colors.white38, fontSize: 14)),
      ],
    ),
  );

  // ── Prochaines Courses ────────────────────────────────────────────
  Widget _buildProchainesCourses() {
    // ★ MANDAT IDENTITE (§5.4) — le couple (réunion réelle, course) est
    //   constitué à la source par `_prochainesCoursesCouples` : plus de
    //   `firstWhere` par numéro de course, plus de `ZtReunion(code:'?')`.
    //   Limite de six, tri par heure et fenêtre des 30 minutes inchangés.
    final couples = _prochainesCoursesCouples.take(6).toList();
    if (couples.isEmpty) return const SizedBox();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _sectionTitle('⏰ Prochaines Courses', action: 'Programme complet', onAction: _allerProgramme),
        ...couples.map((couple) {
          final c = couple.course;
          final reunion = couple.reunion;
          final top1 = c.partantsParRangIA.isNotEmpty ? c.partantsParRangIA.first : null;
          return _ProchainesCourseRow(
            course: c,
            // Lieu de la réunion parente RÉELLE ; vide si le parent n'est pas
            // démontrable (aucun lieu inventé, aucun « ? » affiché).
            lieu: reunion?.lieu ?? '',
            top1: top1,
            // `_ouvrirCourse` ne pousse rien quand `reunion == null`.
            onTap: () => _ouvrirCourse(c, reunion),
          );
        }),
      ],
    );
  }

  // ── Réunions rapides ──────────────────────────────────────────────
  Widget _buildReunions() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _sectionTitle('🏟️ Réunions du Jour', action: 'Voir tout', onAction: _allerProgramme),
        SizedBox(
          height: 130,
          child: ListView.builder(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 16),
            itemCount: _reunions.length,
            itemBuilder: (ctx, i) => _ReunionCard(
              reunion: _reunions[i],
              onTap: () => _allerProgramme(),
            ),
          ),
        ),
      ],
    );
  }

  // ── Loader / Error / Vide ─────────────────────────────────────────
  Widget _buildLoader() => const Padding(
    padding: EdgeInsets.all(60),
    child: Column(
      children: [
        CircularProgressIndicator(color: Color(0xFF4CAF7D)),
        SizedBox(height: 16),
        Text('Chargement PMU...', style: TextStyle(color: Colors.white54)),
      ],
    ),
  );

  /// Bandeau discret affiché pendant la mise à jour réseau
  /// quand le cache local est déjà visible (pas de blocage UI)
  Widget _buildRefreshBanner() => Container(
    margin: const EdgeInsets.fromLTRB(16, 8, 16, 0),
    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
    decoration: BoxDecoration(
      color: const Color(0xFF1A3A5C),
      borderRadius: BorderRadius.circular(8),
      border: Border.all(color: const Color(0xFF4CAF7D).withValues(alpha: 0.3)),
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        const SizedBox(
          width: 14, height: 14,
          child: CircularProgressIndicator(
            color: Color(0xFF4CAF7D),
            strokeWidth: 1.8,
          ),
        ),
        const SizedBox(width: 10),
        Text(
          'Mise à jour PMU en cours…',
          style: TextStyle(
            color: Colors.white.withValues(alpha: 0.65),
            fontSize: 14,
          ),
        ),
      ],
    ),
  );

  Widget _buildError() => Padding(
    padding: const EdgeInsets.all(24),
    child: Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: const Color(0xFFEF5350).withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFFEF5350).withValues(alpha: 0.4)),
      ),
      child: Column(
        children: [
          const Icon(Icons.wifi_off, color: Color(0xFFEF5350), size: 44),
          const SizedBox(height: 12),
          const Text('Impossible de charger le programme PMU',
              style: TextStyle(color: Colors.white, fontSize: 15, fontWeight: FontWeight.bold),
              textAlign: TextAlign.center),
          const SizedBox(height: 6),
          // ★ A21 : message dérivé de l'ISSUE réelle du service. Un `lastError`
          //   nul ne doit jamais produire un encadré d'erreur muet : on retombe
          //   alors sur un libellé neutre, jamais sur « aucune course ».
          Text(
              context.read<DataRefreshService>().lastError ??
                  'Aucune donnée n\'a pu être obtenue. Nouvelle tentative au prochain rafraîchissement.',
              style: const TextStyle(color: Colors.white54, fontSize: 14),
              textAlign: TextAlign.center),
          const SizedBox(height: 16),
          ElevatedButton.icon(
            onPressed: () => _charger(refresh: true),
            icon: const Icon(Icons.refresh),
            label: const Text('Réessayer'),
            style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF2E7D52)),
          ),
        ],
      ),
    ),
  );

  /// ★ BLOC 3 / LOT 3 — A04-7 : bandeau d'erreur D'ACTUALISATION lorsque le
  /// programme reste disponible à l'écran.
  ///
  /// Trois informations, et rien d'autre : la PROVENANCE des données encore
  /// affichées, la CAUSE réelle de l'échec (lue sur `derniereIssue`, jamais
  /// déduite d'une longueur de liste), et un moyen de RÉESSAYER.
  ///
  /// ⚠️ Ce bandeau NE SUPPRIME AUCUNE course et ne touche ni au cache, ni à
  ///    la persistance, ni à un calcul : il ne fait que rendre lisible un
  ///    état que le service publiait déjà (`lastError`).
  Widget _buildBandeauErreurDonneesConservees() {
    final svc = context.read<DataRefreshService>();
    final String cause = svc.lastError ?? 'Actualisation impossible.';
    final String provenance =
        'Dernières données connues conservées (issues du cache local) '
        '• ${svc.lastRefreshLabel}.';

    return Container(
      margin: const EdgeInsets.fromLTRB(16, 8, 16, 4),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: const Color(0xFFEF5350).withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: const Color(0xFFEF5350).withValues(alpha: 0.4)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(Icons.cloud_off, color: Color(0xFFEF5350), size: 20),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  provenance,
                  style: TextStyle(
                    color: Colors.white.withValues(alpha: 0.75),
                    fontSize: 13,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  cause,
                  style: const TextStyle(
                    color: Color(0xFFFF8A80),
                    fontSize: 13,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          TextButton.icon(
            onPressed: () => _charger(refresh: true),
            icon: const Icon(Icons.refresh, size: 16),
            label: const Text('Réessayer'),
            style: TextButton.styleFrom(
              foregroundColor: const Color(0xFF4CAF7D),
              padding: const EdgeInsets.symmetric(horizontal: 8),
              visualDensity: VisualDensity.compact,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildVide() => const Padding(
    padding: EdgeInsets.all(60),
    child: Column(
      children: [
        Text('🏇', style: TextStyle(fontSize: 48)),
        SizedBox(height: 12),
        Text('Aucune course disponible', style: TextStyle(color: Colors.white54, fontSize: 15)),
      ],
    ),
  );

  // ── Utils ─────────────────────────────────────────────────────────
  // ★ CORRECTION BLOC 1 §4 (17/12/2026) — DÉBORDEMENT MESURÉ : 93 px à
  //   droite, `Row:home_screen.dart:2544:12`, contraintes `0<=w<=328.0`,
  //   taille 328×23. CAUSE : le titre et l'action étaient deux `Text` non
  //   contraints dans une `Row` `spaceBetween` ; leur largeur naturelle
  //   cumulée dépassait la largeur disponible. Le titre est désormais
  //   `Expanded` (il occupe la place restante au lieu de pousser l'action
  //   hors de la boîte) et l'action est bornée puis ajustée à l'échelle.
  //   `FittedBox.scaleDown` conserve le texte INTÉGRAL de l'action : aucune
  //   information retirée, aucune erreur Flutter masquée.
  Widget _sectionTitle(String title, {String? action, VoidCallback? onAction}) => Padding(
    padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
    child: Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Expanded(
          child: Text(title, style: const TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.bold), maxLines: 1, overflow: TextOverflow.ellipsis),
        ),
        if (action != null) ...[
          const SizedBox(width: 8),
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 160),
            child: GestureDetector(
              onTap: onAction,
              child: FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerRight,
                child: Text(action, style: const TextStyle(color: Color(0xFF4CAF7D), fontSize: 14), maxLines: 1),
              ),
            ),
          ),
        ],
      ],
    ),
  );

  Widget _iaBadge(double score) {
    // ★ A06 : la couleur du badge de score délègue à la source unique ; le
    //   cas « aucune mesure » garde son propre état (jamais « FAIBLE »).
    final color = couleurPourMesure(score) ?? Colors.white24;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.15),
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: color.withValues(alpha: 0.6)),
      ),
      child: Text(
        score > 0 ? '${score.round()}/100' : '—',
        style: TextStyle(color: color, fontSize: 14, fontWeight: FontWeight.bold),
      ),
    );
  }

  /// Badge confiance globale pour la page Accueil
  Widget _confianceBadgeHome(double confiance) {
    if (confiance <= 0) {
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: 0.05),
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: Colors.white12),
        ),
        child: const Text('IA en calcul…', style: TextStyle(color: Colors.white30, fontSize: 14)),
      );
    }
    final Color c;
    final String lbl;
    // ★ A06 : la catégorie vient de la source unique. L'emoji reste propre à
    //   ce badge (présentation) ; le libellé et la couleur, eux, sont communs.
    final CategorieConfiance categorie =
        categoriePourMesure(confiance) ?? CategorieConfiance.faible;
    c = categorie.couleur;
    lbl = categorie.libelle == 'FORTE'
        ? '🔥 FORTE'
        : categorie.libelle == 'BONNE'
            ? '✅ BONNE'
            : categorie.libelle == 'MOY.'
                ? '⚠️ MOY.'
                : '❌ FAIBLE';

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
      decoration: BoxDecoration(
        color: c.withValues(alpha: 0.15),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: c.withValues(alpha: 0.7), width: 1.5),
      ),
      child: Text(
        '${confiance.toStringAsFixed(0)}% $lbl',
        style: TextStyle(color: c, fontSize: 14, fontWeight: FontWeight.bold),
      ),
    );
  }

  void _ouvrirCourse(ZtCourse course, ZtReunion? reunion) {
    if (reunion == null) return;
    Navigator.push(context, MaterialPageRoute(
      builder: (_) => CourseDetailScreen(course: course, reunion: reunion),
    ));
  }

  /// ★ BLOC 3 / LOT 3 — A19 : UNE SEULE INSTANCE DU PROGRAMME.
  ///
  ///   DÉFAUT MESURÉ AVANT CORRECTION : ce raccourci faisait
  ///       `Navigator.push(MaterialPageRoute(builder: (_) => ProgrammeScreen()))`
  ///   ce qui créait une SECONDE instance de `ProgrammeScreen` empilée
  ///   au-dessus de la coque principale — donc deux jeux d'état, deux
  ///   chargements réseau, et deux « Programmes » simultanés dans la pile
  ///   (constaté depuis trois appelants : l'action « Programme complet », le
  ///   bouton « Voir tout » et le tap sur une carte réunion).
  ///
  ///   CORRECTIF : on passe par la navigation interne existante —
  ///   `NavigationNotifier.goToProgramme()` (main.dart:120, `goTo(2)`) — qui
  ///   SÉLECTIONNE l'onglet Programme DÉJÀ monté. Une seule instance.
  ///
  ///   ⚠️ Aucun remplacement de `MaterialPageRoute` par un autre empilement :
  ///   aucune seconde route n'est conservée.
  void _allerProgramme() {
    context.read<NavigationNotifier>().goToProgramme();
  }

  // ★ v10.24 — Carte "Journée Express" : top 3 courses selon critères Conseils IA
  // (déplacée ici depuis _ReunionCard — nécessite _reunions et context de _HomeScreenState)
  //
  // ★ BLOC 3 / LOT 3 — A01. AVANT : la provenance de la sélection était décidée
  //   par le seul test `conseilCourses.isNotEmpty`. Or `coursesConseilIA` est
  //   VIDE dans deux situations de sens OPPOSÉ :
  //     (a) le bouton `conseils_filtres_actifs` est OFF (l'utilisateur a
  //         désactivé les filtres) ;
  //     (b) le bouton est ON avec des critères et ZÉRO correspondance.
  //   Dans les deux cas, le repli remplissait silencieusement la carte avec
  //   TOUTES les courses de la journée, et le cas (b) présentait cette
  //   sélection générale comme… rien du tout (provenance « scores »).
  //   APRÈS : l'état des filtres est lu sur `conseilsFiltresActifs` ET sur les
  //   critères réellement renseignés. Trois cas distincts :
  //     • filtrage effectif + correspondances → critères nommés + admissibles ;
  //     • filtrage effectif + zéro correspondance → « aucune correspondance »,
  //       JAMAIS de sélection générale de remplacement ;
  //     • pas de filtrage effectif → tri réel des scores, décrit comme tel.
  String _criteresConseilsLabel(AlertService svc) {
    final parts = <String>[];
    final types = svc.conseilsFiltresTypesParis;
    final hippos = svc.conseilsFiltresHippodromes;
    final discs = svc.conseilsFiltresDisciplines;
    final confMin = svc.conseilsFiltresConfianceMin;
    if (types.isNotEmpty) parts.add(types.take(2).join(' / '));
    if (confMin > 0) parts.add('≥$confMin%');
    if (hippos.isNotEmpty) parts.add(hippos.take(2).join(' / '));
    if (discs.isNotEmpty) parts.add(discs.take(2).join(' / '));
    return parts.join(' · ');
  }

  /// État « filtres actifs, zéro correspondance » : la carte reste visible et
  /// nomme les critères, mais n'affiche AUCUNE course — surtout pas une
  /// sélection générale de remplacement (consigne §3.1 A01).
  Widget _buildJourneeExpressSansCorrespondance(bool isMatin, String criteres) {
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 16),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [Color(0xFF0F2027), Color(0xFF1A1A3A)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFFFFD700).withValues(alpha: 0.2)),
      ),
      child: Row(children: [
        Text(isMatin ? '☀️' : '🌙', style: const TextStyle(fontSize: 20)),
        const SizedBox(width: 12),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Text('Journée Express',
                style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 14)),
            const SizedBox(height: 4),
            Text(
              'Aucune course ne correspond à tes critères',
              style: TextStyle(color: Colors.white.withValues(alpha: 0.6), fontSize: 13),
            ),
            if (criteres.isNotEmpty) ...[
              const SizedBox(height: 2),
              Text(
                criteres,
                style: TextStyle(color: Colors.white.withValues(alpha: 0.4), fontSize: 13),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
            ],
          ]),
        ),
        GestureDetector(
          onTap: () => context.read<NavigationNotifier>().goTo(1),
          child: const Text('Critères →',
              style: TextStyle(color: Color(0xFF7C4DFF), fontSize: 13, fontWeight: FontWeight.bold)),
        ),
      ]),
    );
  }

  Widget _buildJourneeExpress() {
    final now = DateTime.now();
    final isMatin = now.hour < 13;
    final alertSvc = AlertService.instance;
    final conseilCourses = alertSvc.coursesConseilIA;

    // ★ A01 : le filtrage n'est « effectif » que si le bouton est ON **et**
    //   qu'au moins un critère est renseigné.
    final criteresLabel = _criteresConseilsLabel(alertSvc);
    final filtrageEffectif = alertSvc.conseilsFiltresActifs && criteresLabel.isNotEmpty;

    final List<({ZtCourse course, ZtReunion reunion})> top3;
    if (filtrageEffectif) {
      top3 = conseilCourses
          .where((e) => e.course.heureDateTime.isAfter(now.subtract(const Duration(minutes: 30))))
          .toList()
        ..sort((a, b) {
          final sA = a.course.partantsParRangIA.isNotEmpty ? a.course.partantsParRangIA.first.scoreIA : 0.0;
          final sB = b.course.partantsParRangIA.isNotEmpty ? b.course.partantsParRangIA.first.scoreIA : 0.0;
          return sB.compareTo(sA);
        });
    } else {
      final all = <({ZtCourse course, ZtReunion reunion})>[];
      for (final r in _reunions) {
        for (final c in r.courses) {
          if (c.partants.isNotEmpty &&
              c.heureDateTime.isAfter(now.subtract(const Duration(minutes: 30)))) {
            all.add((course: c, reunion: r));
          }
        }
      }
      all.sort((a, b) {
        final sA = a.course.partantsParRangIA.isNotEmpty ? a.course.partantsParRangIA.first.scoreIA : 0.0;
        final sB = b.course.partantsParRangIA.isNotEmpty ? b.course.partantsParRangIA.first.scoreIA : 0.0;
        return sB.compareTo(sA);
      });
      top3 = all;
    }

    // ★ A01 : filtrage effectif + zéro correspondance → état dédié. Ne JAMAIS
    //   retomber sur une sélection générale.
    if (filtrageEffectif && top3.isEmpty) {
      return _buildJourneeExpressSansCorrespondance(isMatin, criteresLabel);
    }

    // ★ v10.55 : état vide visible au lieu de SizedBox.shrink().
    // Toutes les courses sont passées (ou aucune donnée) → le widget reste présent,
    // avec un message clair. NE PAS masquer complètement Journée Express.
    // Note : ce n'est PAS lié aux filtres critères (_buildBandeauConseilIA gère ça).
    if (top3.isEmpty) {
      return Container(
        margin: const EdgeInsets.symmetric(horizontal: 16),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 16),
        decoration: BoxDecoration(
          gradient: const LinearGradient(
            colors: [Color(0xFF0F2027), Color(0xFF1A1A3A)],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: const Color(0xFFFFD700).withValues(alpha: 0.2)),
        ),
        child: Row(children: [
          Text(isMatin ? '☀️' : '🌙', style: const TextStyle(fontSize: 20)),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const Text('Journée Express',
                  style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 14)),
              const SizedBox(height: 4),
              Text(
                isMatin
                    ? 'Aucune course disponible pour le moment'
                    : 'Toutes les courses du jour sont terminées',
                style: TextStyle(color: Colors.white.withValues(alpha: 0.4), fontSize: 13),
              ),
            ]),
          ),
        ]),
      );
    }

    final items = top3.take(3).toList();
    // ★ A01 : la provenance suit l'état RÉEL du filtrage, jamais `isNotEmpty`.
    final source = filtrageEffectif
        ? (criteresLabel.isNotEmpty
            ? '🎯 Selon tes critères ($criteresLabel)'
            : '🎯 Selon tes critères')
        : '🏆 Meilleures scores IA';

    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 16),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [Color(0xFF0F2027), Color(0xFF1A1A3A)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFFFFD700).withValues(alpha: 0.3)),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFFFFD700).withValues(alpha: 0.07),
            blurRadius: 12,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 12, 14, 8),
            child: Row(children: [
              Container(
                padding: const EdgeInsets.all(6),
                decoration: BoxDecoration(
                  color: const Color(0xFFFFD700).withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(isMatin ? '☀️' : '🌤️', style: const TextStyle(fontSize: 16)),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  const Text('Journée Express',
                      style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 14)),
                  Text(source,
                      style: TextStyle(color: Colors.white.withValues(alpha: 0.45), fontSize: 14)),
                ]),
              ),
              GestureDetector(
                onTap: () => context.read<NavigationNotifier>().goTo(3),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                  decoration: BoxDecoration(
                    color: const Color(0xFF7C4DFF).withValues(alpha: 0.2),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: const Color(0xFF7C4DFF).withValues(alpha: 0.5)),
                  ),
                  child: const Text('Tout voir →',
                      style: TextStyle(color: Color(0xFF7C4DFF), fontSize: 14, fontWeight: FontWeight.bold)),
                ),
              ),
            ]),
          ),
          const Divider(height: 1, color: Colors.white12),
          ...items.asMap().entries.map((entry) {
            final i = entry.key;
            final item = entry.value;
            final top = item.course.partantsParRangIA;
            final p1 = top.isNotEmpty ? top.first : null;
            final score = p1?.scoreIA ?? 0.0;
            final scoreColor = score >= 80
                ? const Color(0xFF4CAF7D)
                : score >= 65 ? const Color(0xFFFFEA00) : const Color(0xFFFF9800);
            final diffMin = item.course.heureDateTime.difference(now).inMinutes;
            final isTerminee = item.course.heureDateTime.isBefore(now);
            final String heureLabel;
            if (isTerminee) {
              heureLabel = 'Terminée';
            } else if (diffMin < 60) {
              heureLabel = 'Dans ${diffMin}min';
            } else {
              heureLabel = item.course.heure;
            }

            return GestureDetector(
              onTap: () {
                // ★ v9.93 : naviguer directement vers la course (sans async gap)
                Navigator.of(context).push(
                  MaterialPageRoute(
                    builder: (_) => CourseDetailScreen(
                      course:  item.course,
                      reunion: item.reunion,
                    ),
                  ),
                );
              },
              child: Container(
                padding: const EdgeInsets.fromLTRB(14, 9, 14, 9),
                decoration: BoxDecoration(
                  border: i < items.length - 1
                      ? const Border(bottom: BorderSide(color: Colors.white12))
                      : null,
                ),
                child: Row(children: [
                  Container(
                    width: 22, height: 22,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: scoreColor.withValues(alpha: 0.15),
                      shape: BoxShape.circle,
                    ),
                    child: Text('${i + 1}',
                        style: TextStyle(color: scoreColor, fontSize: 14, fontWeight: FontWeight.bold)),
                  ),
                  const SizedBox(width: 10),
                  // ★ v10.52 : Expanded contraint pour éviter le débordement
                  //   sous le badge score (texte sous-titre en maxLines:1 + ellipsis)
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      // Ligne 1 : nom de course + badge Q+
                      Row(children: [
                        Expanded(
                          child: Text(item.course.nom,
                              style: const TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.w600),
                              maxLines: 1, overflow: TextOverflow.ellipsis),
                        ),
                        if (item.course.isQuinte)
                          Container(
                            margin: const EdgeInsets.only(left: 4),
                            padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
                            decoration: BoxDecoration(
                              color: const Color(0xFFFFD700).withValues(alpha: 0.2),
                              borderRadius: BorderRadius.circular(3),
                            ),
                            child: const Text('Q+',
                                style: TextStyle(color: Color(0xFFFFD700), fontSize: 14, fontWeight: FontWeight.bold)),
                          ),
                      ]),
                      // Ligne 2 : lieu + heure + cheval (Expanded pour ne jamais passer sous le badge)
                      Row(children: [
                        Expanded(
                          child: Text(
                            p1 != null
                                ? '${item.reunion.lieu} • $heureLabel • N°${p1.numero} ${p1.nom.split(' ').first}'
                                : '${item.reunion.lieu} • $heureLabel',
                            style: TextStyle(color: Colors.white.withValues(alpha: 0.45), fontSize: 14),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        if (p1 != null) ...[
                          const SizedBox(width: 4),
                          _buildFormeBadgeInline(p1.tendanceForme),
                        ],
                      ]),
                    ]),
                  ),
                  // Badge score : largeur fixe pour ne jamais être poussé
                  const SizedBox(width: 8),
                  SizedBox(
                    width: 52,
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
                      decoration: BoxDecoration(
                        color: scoreColor.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text('${score.round()}%',
                          textAlign: TextAlign.center,
                          style: TextStyle(color: scoreColor, fontSize: 14, fontWeight: FontWeight.bold)),
                    ),
                  ),
                ]),
              ),
            );
          }),
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 4, 14, 10),
            child: Row(children: [
              const Icon(Icons.info_outline, color: Colors.white24, size: 14),
              const SizedBox(width: 5),
              Text(
                '${items.length} course${items.length > 1 ? 's' : ''} — appuie pour voir les conseils',
                style: const TextStyle(color: Colors.white24, fontSize: 14),
              ),
            ]),
          ),
        ],
      ),
    );
  }

  static Widget _buildFormeBadgeInline(TendanceForme forme) {
    switch (forme) {
      case TendanceForme.hausse:      return const Text('📈', style: TextStyle(fontSize: 14));
      case TendanceForme.baisse:      return const Text('📉', style: TextStyle(fontSize: 14));
      case TendanceForme.stable:      return const Text('➡️', style: TextStyle(fontSize: 14));
      case TendanceForme.insuffisant: return const SizedBox.shrink();
    }
  }
}

// ══════════════════════════════════════════════════════════════════════
// WIDGET : Ligne prochaine course
// ══════════════════════════════════════════════════════════════════════
class _ProchainesCourseRow extends StatelessWidget {
  final ZtCourse course;
  final String lieu;
  final ZtPartant? top1;
  final VoidCallback onTap;

  const _ProchainesCourseRow({
    required this.course,
    required this.lieu,
    required this.top1,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        margin: const EdgeInsets.fromLTRB(16, 0, 16, 8),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(
          color: const Color(0xFF1A2F3D).withValues(alpha: 0.7),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: course.isQuinte
                ? const Color(0xFFFFD700).withValues(alpha: 0.4)
                : const Color(0xFF4CAF7D).withValues(alpha: 0.15),
          ),
        ),
        child: Row(
          children: [
            // Heure
            // ★ MANDAT 23/12 — DÉBORDEMENT MESURÉ : `A RenderFlex overflowed by
            //   14 pixels on the bottom`, `Column:home_screen.dart:2980:22`,
            //   contraintes `w=52.0 h=46.0`, taille 52×46.
            //
            //   CAUSE : les dimensions étaient RIGIDES (`width: 52, height: 46`)
            //   alors que deux `Text` de `fontSize: 14` empilés demandent ≈ 68 px
            //   de hauteur naturelle. La boîte ne pouvait pas s'agrandir et le
            //   contenu était rogné de 14 px — une information cachée à
            //   l'utilisateur.
            //
            //   CORRECTIF : des MINIMA, pas des tailles fixes. La boîte garde au
            //   moins 52 de large et 46 de haut (donc l'alignement de la colonne
            //   et l'aspect d'origine sont préservés quand le contenu tient),
            //   mais peut grandir si le contenu l'exige — ce qui n'arrive déjà
            //   plus avec `mainAxisSize.min` ci-dessous.
            //
            //   AUCUNE information retirée : l'heure, le numéro de course et les
            //   tailles de police (14, gras/ normal) sont INCHANGÉS. Aucun texte
            //   tronqué, aucune ellipse, aucune erreur Flutter masquée.
            //
            //   ⚠️ Ce débordement est DISTINCT des trois corrigés en G.44
            //      (`51eb158` : `_buildStatsBanner`, `_sectionTitle`,
            //      `_ReunionCard`). Ces trois corrections sont préservées.
            Container(
              constraints: const BoxConstraints(
                minWidth: 52,
                minHeight: 46,
              ),
              decoration: BoxDecoration(
                color: const Color(0xFF0D1B2A),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                // ★ MANDAT 23/12 — la colonne prend la hauteur NATURELLE de son
                //   contenu au lieu de la hauteur maximale imposée par la
                //   contrainte parente (`mainAxisSize: max` par défaut).
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(course.heure,
                      style: const TextStyle(color: Color(0xFF4CAF7D), fontSize: 14, fontWeight: FontWeight.bold)),
                  Text('C${course.numCourse}',
                      style: const TextStyle(color: Colors.white38, fontSize: 14)),
                ],
              ),
            ),
            const SizedBox(width: 10),

            // Infos course
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      if (course.isQuinte)
                        Container(
                          margin: const EdgeInsets.only(right: 4),
                          padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
                          decoration: BoxDecoration(
                            color: const Color(0xFFFFD700).withValues(alpha: 0.2),
                            borderRadius: BorderRadius.circular(3),
                          ),
                          child: const Text('Q+', style: TextStyle(color: Color(0xFFFFD700), fontSize: 14, fontWeight: FontWeight.bold)),
                        ),
                      Expanded(
                        child: Text(course.nom,
                            style: const TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.w600),
                            maxLines: 1, overflow: TextOverflow.ellipsis),
                      ),
                    ],
                  ),
                  Text(
                    '$lieu • ${course.distanceAffichee} • ${course.type} • ${course.partants.length}🐴',
                    style: const TextStyle(color: Colors.white38, fontSize: 14),
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ),
            ),

            // Favori IA
            if (top1 != null) ...[
              const SizedBox(width: 8),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                    decoration: BoxDecoration(
                      color: const Color(0xFF7C4DFF).withValues(alpha: 0.15),
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Text('N°${top1!.numero}', style: const TextStyle(color: Color(0xFF7C4DFF), fontSize: 14, fontWeight: FontWeight.bold)),
                  ),
                  const SizedBox(height: 2),
                  Text('${top1!.scoreIA.round()}pts', style: const TextStyle(color: Colors.white30, fontSize: 14)),
                ],
              ),
            ],
            const SizedBox(width: 4),
            const Icon(Icons.chevron_right, color: Colors.white24, size: 16),
          ],
        ),
      ),
    );
  }
}

// ══════════════════════════════════════════════════════════════════════
// WIDGET : Carte réunion
// ══════════════════════════════════════════════════════════════════════
class _ReunionCard extends StatelessWidget {
  final ZtReunion reunion;
  final VoidCallback onTap;
  const _ReunionCard({required this.reunion, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final color = Color(reunion.disciplineColor);
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: 140,
        margin: const EdgeInsets.only(right: 10),
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: const Color(0xFF1A2F3D),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: color.withValues(alpha: 0.4)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Row(
              children: [
                Text(reunion.disciplineIcon, style: const TextStyle(fontSize: 18)),
                const Spacer(),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
                  decoration: BoxDecoration(
                    color: color.withValues(alpha: 0.15),
                    borderRadius: BorderRadius.circular(4),
                  ),
                  child: Text(reunion.code, style: TextStyle(color: color, fontSize: 14, fontWeight: FontWeight.bold)),
                ),
              ],
            ),
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(reunion.lieu,
                    style: const TextStyle(color: Colors.white, fontSize: 14, fontWeight: FontWeight.bold),
                    maxLines: 1, overflow: TextOverflow.ellipsis),
                // ★ CORRECTION BLOC 1 §4 (17/12/2026) — DÉBORDEMENT MESURÉ :
                //   2 px en bas, `Column:home_screen.dart:3035:16`, contraintes
                //   `w=114.0 h=104.0`. CAUSE : la carte fait 140 px de large
                //   avec 12 px de padding et 10 px de marge, donc 114 px de
                //   contenu ; à cette largeur, les libellés courts passaient sur
                //   DEUX lignes et la colonne interne dépassait la hauteur
                //   imposée de 104 px. Les deux libellés sont bornés à UNE
                //   ligne et ajustés à l'échelle : la hauteur redevient celle
                //   prévue, sans retirer d'information ni tronquer le texte.
                SizedBox(
                  width: double.infinity,
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerLeft,
                    child: Text('${reunion.courses.length} course${reunion.courses.length > 1 ? 's' : ''}',
                        style: TextStyle(color: Colors.white.withValues(alpha: 0.5), fontSize: 14), maxLines: 1),
                  ),
                ),
                SizedBox(
                  width: double.infinity,
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerLeft,
                    child: Text('${reunion.totalPartants} chevaux',
                        style: TextStyle(color: color.withValues(alpha: 0.8), fontSize: 14), maxLines: 1),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

}

// ════════════════════════════════════════════════════════════════════════════
//  ★ v10.68 : Widgets privés — Présence IA Accueil
// ════════════════════════════════════════════════════════════════════════════

/// Icône 🧠 avec glow breathing discret selon l'importance du signal IA.
///
/// DESIGN :
///   - Animation lente (8-10s), scale 1.0 ↔ 1.04 — presque "respirant"
///   - 3 niveaux de glow : faible (bleu très léger), important (bleu), premium (orangé)
///   - Clic → bottom sheet IA (interaction volontaire uniquement)
///
/// RÈGLE : ne jamais clignoter rapidement — fatigue visuelle immédiate.
class _IaGlowIcon extends StatelessWidget {
  final IaNarrativeImportance importance;
  final VoidCallback onTap;

  const _IaGlowIcon({required this.importance, required this.onTap});

  @override
  Widget build(BuildContext context) {
    // Couleurs de glow selon importance
    final Color glowColor;
    switch (importance) {
      case IaNarrativeImportance.premium:
        glowColor = const Color(0x66FF9800); // orangé discret
      case IaNarrativeImportance.important:
        glowColor = const Color(0x5567B7FF); // bleu marqué
      case IaNarrativeImportance.normal:
        glowColor = const Color(0x334FC3F7); // bleu très léger
      case IaNarrativeImportance.faible:
        glowColor = const Color(0x1A4FC3F7); // quasi invisible
    }

    return GestureDetector(
      onTap: onTap,
      child: TweenAnimationBuilder<double>(
        tween: Tween<double>(begin: 1.0, end: 1.04),
        duration: const Duration(seconds: 9),
        curve: Curves.easeInOut,
        // Répéter manuellement : à la fin → relancer en sens inverse
        onEnd: () {
          // TweenAnimationBuilder ne répète pas — on utilise un wrapper avec key
          // pour déclencher un nouveau cycle. Voir _IaGlowIconAnimated.
        },
        builder: (_, scale, child) => Transform.scale(
          scale: scale,
          child: child,
        ),
        child: Container(
          width: 36, height: 36,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: const Color(0xFF1A1A3A),
            border: Border.all(
              color: glowColor.withValues(alpha: 0.8),
              width: 1.2,
            ),
            boxShadow: [
              BoxShadow(
                color: glowColor,
                blurRadius: importance == IaNarrativeImportance.premium ? 14 : 8,
                spreadRadius: 1,
              ),
            ],
          ),
          child: const Center(
            child: Text('🧠', style: TextStyle(fontSize: 16)),
          ),
        ),
      ),
    );
  }
}

/// Bottom sheet IA premium — affiché au clic sur 🧠.
///
/// RÈGLE : max 2 phrases toujours, jamais de contenu long.
/// DESIGN : fond sombre, coins arrondis, hauteur ~45-50%, animation fluide.
class _IaBulleBottomSheet extends StatelessWidget {
  final String message;
  final IaNarrativeImportance importance;

  const _IaBulleBottomSheet({
    required this.message,
    required this.importance,
  });

  @override
  Widget build(BuildContext context) {
    // Couleur accent selon importance
    final Color accentColor;
    switch (importance) {
      case IaNarrativeImportance.premium:
        accentColor = const Color(0xFFFF9800);
      case IaNarrativeImportance.important:
        accentColor = const Color(0xFF67B7FF);
      case IaNarrativeImportance.normal:
      case IaNarrativeImportance.faible:
        accentColor = const Color(0xFF7C4DFF);
    }

    return Container(
      decoration: const BoxDecoration(
        color: Color(0xFF0F1722),
        borderRadius: BorderRadius.only(
          topLeft:  Radius.circular(24),
          topRight: Radius.circular(24),
        ),
      ),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(24, 20, 24, 32),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              // Poignée de drag
              Container(
                width: 40, height: 4,
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.2),
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              const SizedBox(height: 20),

              // En-tête IA
              Row(
                children: [
                  Container(
                    width: 40, height: 40,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: accentColor.withValues(alpha: 0.12),
                      border: Border.all(color: accentColor.withValues(alpha: 0.4)),
                    ),
                    child: const Center(
                      child: Text('🧠', style: TextStyle(fontSize: 18)),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'IA Eureka',
                        style: TextStyle(
                          color: accentColor,
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      Text(
                        'Analyse du jour',
                        style: TextStyle(
                          color: Colors.white.withValues(alpha: 0.4),
                          fontSize: 13,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
              const SizedBox(height: 20),

              // Séparateur
              Container(
                height: 1,
                color: Colors.white.withValues(alpha: 0.07),
              ),
              const SizedBox(height: 20),

              // ── Message narratif (max 2 phrases) ─────────────────────
              Align(
                alignment: Alignment.centerLeft,
                child: Text(
                  message,
                  style: TextStyle(
                    color: Colors.white.withValues(alpha: 0.88),
                    fontSize: 15,
                    height: 1.6,
                    fontStyle: FontStyle.normal,
                  ),
                ),
              ),
              const SizedBox(height: 24),

              // Bouton fermeture
              GestureDetector(
                onTap: () => Navigator.pop(context),
                child: Container(
                  padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 28),
                  decoration: BoxDecoration(
                    color: accentColor.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(30),
                    border: Border.all(color: accentColor.withValues(alpha: 0.3)),
                  ),
                  child: Text(
                    'Compris',
                    style: TextStyle(
                      color: accentColor,
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
