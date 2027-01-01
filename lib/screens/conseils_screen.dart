// ═══════════════════════════════════════════════════════════════════
//  ONGLET CONSEILS IA — Recommandations par course (Zone-Turf)
//  v10.22 : Panneau filtres avancés (Type Paris multi, Confiance min,
//           Hippodrome multi, Discipline multi) + persistance prefs
// ═══════════════════════════════════════════════════════════════════
import 'package:pronostic_hippique/widgets/adaptation/cadre_adaptatif.dart';
import '../widgets/type_pari_badge.dart';
import 'package:flutter/foundation.dart' show kDebugMode;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../widgets/favori_button.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../main.dart' show NavigationNotifier;
import '../models/zt_models.dart';
import '../services/zone_turf_service.dart';
import '../services/data_refresh_service.dart';
import '../services/alert_service.dart';
// ★ §2/§3 — point d'entrée UNIQUE des consommateurs : il lit la décision
//   persistée à T0, et ne décide à l'instant que s'il n'y en a aucune.
import '../services/decision_persistee_course.dart'
    show DecisionCourse, deciderOuLire;
// ★ É10-L3-11 / §4 — vocabulaire D3 : `p` et `P_B` en POURCENTAGE, score en
//   POINTS. Aucun calcul : ce module ne fait que formater des grandeurs
//   produites ailleurs, et n'importe aucun module de recalage (R-13.1).
import '../services/presentation_probabilites_ia.dart'
    show
        GrandeurAffichee,
        PresentationProbabilites,
        presenterProbabilites,
        presenterSansDistributionConservee,
        kUniteScoreIa;
// ★ É10-L3-11 — la distribution de l'INSTANT, par le producteur EXISTANT.
//   `contexteD4PourCourse` est le seul endroit qui décide quelles données
//   servent à l'arbitrage ; on ne choisit pas de probabilités ici.
import '../services/recherche/decision_d4_course.dart'
    show ContexteD4, contexteD4PourCourse;
import '../providers/pmu_provider.dart';
import '../widgets/bet_bottom_sheet.dart';
import '../widgets/arrivee_reelle_widget.dart';
// ★ CHANTIER 56 / LOT 3 / É9 — les deux pronostics, format compact.
import '../widgets/ia/ligne_double_compacte.dart';
import 'course_detail_screen.dart';
import '../utils/discipline_utils.dart'; // ★ v10.53 — normalisation UI discipline

// ── Clés SharedPreferences ─────────────────────────────────────────
const _kTypesParis     = 'conseils_filtres_types_paris';
const _kConfianceMin   = 'conseils_filtres_confiance_min';
const _kHippodromes    = 'conseils_filtres_hippodromes';
const _kDisciplines    = 'conseils_filtres_disciplines';
const _kTriMode        = 'conseils_filtres_tri_mode'; // ★ v10.24 audit
const _kFiltresActifs  = 'conseils_filtres_actifs';   // ★ v9.93 : état ON/OFF

class ConseilsScreen extends StatefulWidget {
  /// Permet au Backtesting d'injecter des filtres (une seule fois, sans écraser
  /// les modifs manuelles ultérieures).
  final List<String>? initTypesParis;
  final int?          initConfianceMin;
  final List<String>? initHippodromes;
  final List<String>? initDisciplines;

  const ConseilsScreen({
    super.key,
    this.initTypesParis,
    this.initConfianceMin,
    this.initHippodromes,
    this.initDisciplines,
  });

  @override
  State<ConseilsScreen> createState() => _ConseilsScreenState();
}

class _ConseilsScreenState extends State<ConseilsScreen> {
  List<ZtReunion> _reunions = [];
  bool _loading = true;
  String? _error;
  String _triMode = 'Confiance';

  // ── Filtres ON/OFF global ─────────────────────────────────────────
  bool _filtresActifs = true; // true = filtres appliqués

  // ── Filtres avancés ───────────────────────────────────────────────
  final Set<String> _selectedTypesParis    = {};
  final Set<String> _selectedHippodromes   = {};
  final Set<String> _selectedDisciplines   = {};
  int    _confianceMin    = 0;   // 0 = pas de filtre
  final TextEditingController _confianceCtrl = TextEditingController(text: '0');

  // ── ★ v10.29 : écoute NavigationNotifier pour détecter l'arrivée sur cet onglet ──
  NavigationNotifier? _navNotifier;
  int _lastNavIndex = -1;

  @override
  void initState() {
    super.initState();
    _chargerPrefs().then((_) => _charger());
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // ★ v10.29 : abonnement au NavigationNotifier — UNE SEULE FOIS
    final nav = context.read<NavigationNotifier>();
    if (_navNotifier != nav) {
      _navNotifier?.removeListener(_onNavChanged);
      _navNotifier = nav;
      _navNotifier!.addListener(_onNavChanged);
    }
  }

  /// ★ v10.29 : appelé à chaque changement d'onglet
  void _onNavChanged() {
    final nav = _navNotifier;
    if (nav == null || !mounted) return;
    final newIndex = nav.index;
    // On est SUR l'onglet Conseils (index 1) et on y arrive depuis ailleurs
    if (newIndex == 1 && _lastNavIndex != 1) {
      _rechargerSiInjectPending();
    }
    _lastNavIndex = newIndex;
  }

  /// ★ v10.29 : lit le flag inject et applique les filtres si présents
  /// ★ AUDIT 24/12 — CORRECTION n°10 : LE BOOLÉEN DE CONSOMMATION DU FLAG EST
  ///   CONSULTÉ.
  ///
  ///   ── LE DÉFAUT MESURÉ ────────────────────────────────────────────────
  ///   `await prefs.setBool('conseils_inject_pending', false)` jetait son
  ///   booléen. Si le magasin REFUSAIT cette écriture (false, sans exception),
  ///   le flag restait à `true` sur le disque : à CHAQUE retour sur l'onglet
  ///   Conseils (`_onNavChanged`), les filtres étaient ré-appliqués, écrasant
  ///   les réglages que l'utilisateur venait de faire à la main. Le flag est
  ///   l'unique mécanisme « à consommer une fois » : il doit donc être
  ///   réellement consommé.
  ///
  ///   ── LE CORRECTIF ─────────────────────────────────────────────────────
  ///   Le booléen est collecté. En cas de refus : un signalement est affiché
  ///   (l'injection se répétera, l'utilisateur le sait) — mais les filtres
  ///   sont tout de même appliqués une fois, aucune donnée n'est perdue.
  ///   Aucun mécanisme nouveau : le flag reste le seul canal.
  Future<void> _rechargerSiInjectPending() async {
    final prefs = await SharedPreferences.getInstance();
    final inject = prefs.getBool('conseils_inject_pending') ?? false;
    if (!inject) return;
    // Consommer le flag immédiatement
    final bool flagConsomme = await prefs.setBool('conseils_inject_pending', false);
    if (!flagConsomme) {
      if (kDebugMode) {
        debugPrint('[Conseils] ⚠️ flag d\'inject NON consommé (refus du '
            'stockage) : les filtres seront ré-appliqués au prochain focus');
      }
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
                '⚠️ Filtres transférés, mais le marqueur de transfert n\'a pas '
                'pu être consommé (stockage indisponible) : ils pourront être '
                'ré-appliqués au prochain retour sur cet onglet.'),
            backgroundColor: Color(0xFFB71C1C),
            duration: Duration(seconds: 4),
          ),
        );
      }
    }
    final types = prefs.getStringList(_kTypesParis)  ?? [];
    final hipps = prefs.getStringList(_kHippodromes) ?? [];
    final discs = prefs.getStringList(_kDisciplines) ?? [];
    final conf  = prefs.getInt(_kConfianceMin) ?? 0;
    if (!mounted) return;
    setState(() {
      _selectedTypesParis  ..clear()..addAll(types);
      _selectedHippodromes ..clear()..addAll(hipps);
      _selectedDisciplines ..clear()..addAll(discs);
      _confianceMin = conf;
      _confianceCtrl.text = conf == 0 ? '0' : '$conf';
      // Activer les filtres automatiquement si des critères sont présents
      if (types.isNotEmpty || hipps.isNotEmpty || discs.isNotEmpty || conf > 0) {
        _filtresActifs = true;
      }
    });
  }



  @override
  void dispose() {
    _navNotifier?.removeListener(_onNavChanged);
    _confianceCtrl.dispose();
    super.dispose();
  }

  // ── Persistance ───────────────────────────────────────────────────
  Future<void> _chargerPrefs() async {
    final prefs = await SharedPreferences.getInstance();
    final types  = prefs.getStringList(_kTypesParis)  ?? [];
    final hipps  = prefs.getStringList(_kHippodromes) ?? [];
    final discs  = prefs.getStringList(_kDisciplines) ?? [];
    final conf   = prefs.getInt(_kConfianceMin) ?? 0;
    final tri    = prefs.getString(_kTriMode)   ?? 'Confiance';
    final actifs = prefs.getBool(_kFiltresActifs) ?? true; // ★ v9.93
    if (!mounted) return;
    setState(() {
      _selectedTypesParis  ..clear()..addAll(types);
      _selectedHippodromes ..clear()..addAll(hipps);
      _selectedDisciplines ..clear()..addAll(discs);
      _confianceMin = conf;
      _confianceCtrl.text = conf == 0 ? '0' : '$conf';
      _triMode = tri;
      _filtresActifs = actifs; // ★ v9.93 : restaurer l'état ON/OFF
    });
  }

  Future<void> _sauvegarderPrefs() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList(_kTypesParis,   _selectedTypesParis.toList());
    await prefs.setStringList(_kHippodromes,  _selectedHippodromes.toList());
    await prefs.setStringList(_kDisciplines,  _selectedDisciplines.toList());
    await prefs.setInt(_kConfianceMin,        _confianceMin);
    await prefs.setString(_kTriMode,          _triMode);
    await prefs.setBool(_kFiltresActifs,      _filtresActifs); // ★ v9.93
  }

  // ── v10.29 : inject via SharedPreferences + listener NavigationNotifier ──
  // (appliquerFiltresBt supprimé — l'inject se fait désormais via _rechargerSiInjectPending)

  Future<void> _charger({bool refresh = false}) async {
    if (!refresh) {
      final svc = context.read<DataRefreshService>();
      if (svc.reunions.isNotEmpty) {
        if (mounted) setState(() { _reunions = svc.reunions; _loading = false; _error = null; });
        return;
      }
    }
    setState(() { _loading = true; _error = null; });
    try {
      final svc = context.read<DataRefreshService>();
      if (refresh) {
        await svc.refresh();
        if (mounted) setState(() { _reunions = svc.reunions; _loading = false; });
      } else {
        final r = await ZoneTurfService.chargerProgramme(forceRefresh: false);
        if (mounted) setState(() { _reunions = r; _loading = false; });
      }
    } catch (e) {
      if (mounted) setState(() { _error = e.toString(); _loading = false; });
    }
  }

  // ── Listes dynamiques depuis les données du jour ──────────────────
  List<String> get _hippodromesDisponibles {
    final set = <String>{};
    for (final r in _reunions) {
      if (r.lieu.isNotEmpty) set.add(r.lieu.toUpperCase());
    }
    return set.toList()..sort();
  }

  List<String> get _disciplinesDisponibles {
    // ★ v10.53 — normaliserDisciplineUI() : Trot/Monté/Plat/Obstacle (labels stables)
    // Évite les doublons type 'TROT ATTELE' / 'trot attelé' / 'Course attelée'
    final set = <String>{};
    for (final r in _reunions) {
      if (r.discipline.isNotEmpty) set.add(normaliserDisciplineUI(r.discipline));
    }
    return set.toList()..sort();
  }

  // ── Accesseur filtré et trié ──────────────────────────────────────
  List<({ZtCourse course, ZtReunion reunion})> get _coursesAvecPartants {
    final list = <({ZtCourse course, ZtReunion reunion})>[];
    for (final r in _reunions) {
      for (final c in r.courses) {
        if (c.partants.isNotEmpty) list.add((course: c, reunion: r));
      }
    }

    // ── Filtres actifs (seulement si le toggle global est ON) ────────
    final filtered = list.where((item) {
      if (!_filtresActifs) return true; // toggle OFF → tout afficher
      final typePari = _getTypePariPourCourse(item.course);
      final scoreTop = item.course.partantsParRangIA.isNotEmpty
          ? item.course.partantsParRangIA.first.scoreIA
          : 0.0;
      final hippo = item.reunion.lieu.toUpperCase();
      final disc  = normaliserDisciplineUI(item.reunion.discipline); // ★ v10.53

      // Type de pari (multi)
      if (_selectedTypesParis.isNotEmpty && !_selectedTypesParis.contains(typePari)) return false;
      // Confiance min
      if (_confianceMin > 0 && scoreTop < _confianceMin) return false;
      // Hippodrome (multi)
      if (_selectedHippodromes.isNotEmpty && !_selectedHippodromes.contains(hippo)) return false;
      // Discipline (multi)
      if (_selectedDisciplines.isNotEmpty && !_selectedDisciplines.contains(disc)) return false;

      return true;
    }).toList();

    // ── Tri ──────────────────────────────────────────────────────────
    switch (_triMode) {
      case 'Confiance':
        filtered.sort((a, b) {
          final sA = a.course.partantsParRangIA.isNotEmpty ? a.course.partantsParRangIA.first.scoreIA : 0;
          final sB = b.course.partantsParRangIA.isNotEmpty ? b.course.partantsParRangIA.first.scoreIA : 0;
          return sB.compareTo(sA);
        });
        break;
      case 'Heure':
        filtered.sort((a, b) => a.course.heure.compareTo(b.course.heure));
        break;
    }
    return filtered;
  }

  // Toutes les courses (sans filtre) — pour les badges de comptage
  List<({ZtCourse course, ZtReunion reunion})> get _allCoursesWithPartants {
    final list = <({ZtCourse course, ZtReunion reunion})>[];
    for (final r in _reunions) {
      for (final c in r.courses) {
        if (c.partants.isNotEmpty) list.add((course: c, reunion: r));
      }
    }
    return list;
  }

  // ── Nombre de filtres actifs (pour le badge du bouton) ────────────
  int get _nbFiltresActifs {
    int n = 0;
    if (_selectedTypesParis.isNotEmpty)  n++;
    if (_confianceMin > 0)              n++;
    if (_selectedHippodromes.isNotEmpty) n++;
    if (_selectedDisciplines.isNotEmpty) n++;
    return n;
  }

  // ── Calcule le type de pari recommandé pour une course ────────────
  //
  // ★ CORRECTION BLOC 1 (BL1-A02 / BL1-A08 / BL1-A14 / BL3-A26) — SOURCE UNIQUE
  //
  //   AVANT : cette méthode contenait une cascade FIGÉE (80 / 75 / 65 / 50 / 35
  //   et 75-60-55 / 60-50-40-35 pour Quinté/Quarté) qui n'accédait JAMAIS aux
  //   seuils adaptatifs (`grep seuilsConfiance` dans ce fichier → 0 occurrence).
  //   Elle affichait donc un type de pari différent de Best Bet pour la MÊME
  //   course dès que l'IA avait appris, et jusqu'à 20 points d'écart sur le
  //   seuil Tiercé (25–55 adaptatif contre 35 figé).
  //
  //   APRÈS : délégation à `cascadeRecommandation()`. Les valeurs numériques
  //   des branches Quarté/Quinté/Classique sont identiques à celles d'avant
  //   (elles sont des constantes de sélection, pas des seuils appris) ; pour
  //   les courses ordinaires, les littéraux 80/75/65/50/35 sont remplacés par
  //   les seuils ADAPTATIFS dont ils étaient la copie — seuils dont les
  //   valeurs par défaut sont précisément 80/75/65/50/35. Comportement
  //   identique sur une installation neuve, apprentissage enfin respecté.
  String _getTypePariPourCourse(ZtCourse course) {
    final sorted = course.partantsParRangIA;
    if (sorted.isEmpty) return 'À surveiller';
    // ★ §3 DE L'ARBITRAGE — on LIT la décision persistée à T0 ; on ne la
    //   reconstruit pas avec les seuils d'aujourd'hui. Repli sur une décision
    //   d'INSTANT seulement s'il n'existe aucune fiche pour cette course.
    return deciderOuLire(course: course).recommandation.typePari;
  }

  // ── Définition statique des types de pari ─────────────────────────
  static const List<(String label, String icon, Color color)> _filtresParis = [
    ('Simple Gagnant', '🏆',   Color(0xFFFFD700)),
    ('Simple Placé',   '🎯',   Color(0xFF26C6DA)),
    ('Gagnant+Placé',  '🎯🏆', Color(0xFF7C4DFF)),
    ('Couplé Gagnant', '💑',   Color(0xFFFF7043)),
    ('Couplé Placé',   '💑🎯', Color(0xFFFFB74D)),
    ('Tiercé',         '3️⃣',  Color(0xFFAB47BC)),
    ('Quarté+',        '4️⃣',  Color(0xFF26A69A)),
    ('Quinté+',        '⭐',   Color(0xFFFFD700)),
    ('À surveiller',   '👁️',  Color(0xFF78909C)),
  ];

  // Statistiques globales (après filtres)
  int    get _totalCourses    => _coursesAvecPartants.length;
  double get _confianceMoyenne {
    if (_coursesAvecPartants.isEmpty) return 0;
    final scores = _coursesAvecPartants.map((i) {
      final top = i.course.partantsParRangIA;
      return top.isNotEmpty ? top.first.scoreIA : 0.0;
    });
    return scores.reduce((a, b) => a + b) / scores.length;
  }

  // ── Réinitialiser tous les filtres ───────────────────────────────
  void _resetFiltres() {
    setState(() {
      _selectedTypesParis.clear();
      _selectedHippodromes.clear();
      _selectedDisciplines.clear();
      _confianceMin = 0;
      _confianceCtrl.text = '0';
    });
    _sauvegarderPrefs();
  }

  @override
  Widget build(BuildContext context) {
    final svc = context.watch<DataRefreshService>();
    if (!_loading && svc.reunions.isNotEmpty && _reunions != svc.reunions) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) setState(() { _reunions = svc.reunions; });
      });
    }
    return Scaffold(
      backgroundColor: const Color(0xFF0D1B2A),
      body: SafeArea(
        child: CorpsAdaptatif(
          children: [
            _buildHeader(),
            if (!_loading && _error == null && _reunions.isNotEmpty)
              _buildBandeauFiltres(),
            Expanded(child: _buildBody()),
          ],
        ),
      ),
    );
  }

  // ── HEADER : toute la barre sur UNE seule ligne ─────────────────
  Widget _buildHeader() {
    final hasFiltres = _nbFiltresActifs > 0;
    final filtreColor = _filtresActifs && hasFiltres
        ? const Color(0xFF7C4DFF)
        : Colors.white54;

    return Container(
      padding: const EdgeInsets.fromLTRB(12, 10, 8, 10),
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          colors: [Color(0xFF1A1A3A), Color(0xFF0D1B2A)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [

          // ══ LIGNE 1 : icône + titre + sous-titre + spinner + refresh ══
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Container(
                padding: const EdgeInsets.all(7),
                decoration: BoxDecoration(
                  color: const Color(0xFF7C4DFF).withValues(alpha: 0.2),
                  borderRadius: BorderRadius.circular(9),
                  border: Border.all(color: const Color(0xFF7C4DFF).withValues(alpha: 0.4)),
                ),
                child: const Text('✨', style: TextStyle(fontSize: 17)),
              ),
              const SizedBox(width: 9),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Text('Conseils IA',
                        style: TextStyle(
                            color: Colors.white,
                            fontSize: 16,
                            fontWeight: FontWeight.bold)),
                    // ★ AUDIT 24/12 — BLOC 1, famille « absence de donnée
                    //   présentée comme une mesure ».
                    //
                    //   DÉFAUT MESURÉ : la garde était `_reunions.isNotEmpty`
                    //   seulement. Avec des réunions chargées mais AUCUNE
                    //   course munie de partants (filtre restrictif, partants
                    //   non publiés), `_totalCourses == 0` et
                    //   `_confianceMoyenne == 0` → le bandeau annonçait
                    //   « 0 course analysées • confiance moy. 0 % », c.-à-d.
                    //   une ABSENCE de données présentée comme une moyenne
                    //   mesurée à zéro. Le corps de l'écran, lui, affichait
                    //   déjà « Aucun conseil disponible » (l.822).
                    //   Correctif : le bandeau n'est rendu que s'il y a au
                    //   moins une course réellement analysée. Aucune valeur
                    //   n'est modifiée ; seul le cas « zéro course » cesse
                    //   d'être affiché comme un 0 %.
                    if (!_loading && _reunions.isNotEmpty && _totalCourses > 0)
                      Text(
                        '$_totalCourses course${_totalCourses > 1 ? 's' : ''}'
                        ' analysées • confiance moy. ${_confianceMoyenne.round()}%',
                        style: TextStyle(
                            color: Colors.white.withValues(alpha: 0.5),
                            fontSize: 11),
                        overflow: TextOverflow.ellipsis,
                      )
                    else
                      Text('Algorithme multi-critères PMU',
                          style: TextStyle(
                              color: Colors.white.withValues(alpha: 0.5),
                              fontSize: 11)),
                  ],
                ),
              ),
              if (_loading)
                const Padding(
                  padding: EdgeInsets.only(right: 4),
                  child: SizedBox(
                      width: 18, height: 18,
                      child: CircularProgressIndicator(
                          color: Color(0xFF7C4DFF), strokeWidth: 2)),
                ),
              SizedBox(
                width: 34,
                child: IconButton(
                  padding: EdgeInsets.zero,
                  onPressed: () => _charger(refresh: true),
                  icon: const Icon(Icons.refresh,
                      color: Color(0xFF7C4DFF), size: 19),
                ),
              ),
            ],
          ),

          const SizedBox(height: 10),

          // ══ LIGNE 2 : Filtres | Confiance | Heure | ON/OFF ══
          LigneFluide(
            children: [
              // ── Bouton Filtres avec badge ──
              GestureDetector(
                onTap: _ouvrirPanneauFiltres,
                child: Stack(
                  clipBehavior: Clip.none,
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 10, vertical: 7),
                      decoration: BoxDecoration(
                        color: hasFiltres && _filtresActifs
                            ? const Color(0xFF7C4DFF).withValues(alpha: 0.22)
                            : const Color(0xFF1A2F3D),
                        borderRadius: BorderRadius.circular(18),
                        border: Border.all(
                          color: hasFiltres && _filtresActifs
                              ? const Color(0xFF7C4DFF)
                              : Colors.white.withValues(alpha: 0.15),
                          width: hasFiltres && _filtresActifs ? 1.5 : 1.0,
                        ),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(Icons.tune, color: filtreColor, size: 15),
                          const SizedBox(width: 5),
                          Text('Filtres',
                              style: TextStyle(
                                  color: filtreColor,
                                  fontSize: 13,
                                  fontWeight: hasFiltres && _filtresActifs
                                      ? FontWeight.bold
                                      : FontWeight.normal)),
                        ],
                      ),
                    ),
                    if (hasFiltres)
                      Positioned(
                        top: -5, right: -4,
                        child: Container(
                          width: 17, height: 17,
                          decoration: BoxDecoration(
                            color: _filtresActifs
                                ? const Color(0xFFFF1744)
                                : Colors.white24,
                            shape: BoxShape.circle,
                          ),
                          child: Center(
                            child: Text('$_nbFiltresActifs',
                                style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 10,
                                    fontWeight: FontWeight.bold)),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(width: 7),

              // ── Tri Confiance / Heure ──
              ...['Confiance', 'Heure'].map((t) {
                final sel = _triMode == t;
                return GestureDetector(
                  onTap: () {
                    setState(() => _triMode = t);
                    _sauvegarderPrefs();
                  },
                  child: Container(
                    margin: const EdgeInsets.only(right: 7),
                    padding: const EdgeInsets.symmetric(
                        horizontal: 10, vertical: 7),
                    decoration: BoxDecoration(
                      color: sel
                          ? const Color(0xFF00E5FF).withValues(alpha: 0.15)
                          : const Color(0xFF1A2F3D),
                      borderRadius: BorderRadius.circular(18),
                      border: Border.all(
                        color: sel
                            ? const Color(0xFF00E5FF)
                            : Colors.white.withValues(alpha: 0.13),
                        width: sel ? 1.5 : 1.0,
                      ),
                    ),
                    child: Text(t,
                        style: TextStyle(
                            color: sel
                                ? const Color(0xFF00E5FF)
                                : Colors.white38,
                            fontSize: 13,
                            fontWeight: sel
                                ? FontWeight.bold
                                : FontWeight.normal)),
                  ),
                );
              }),

              const Spacer(),

              // ── ON / OFF ──
              GestureDetector(
                onTap: () {
                  setState(() => _filtresActifs = !_filtresActifs);
                  _sauvegarderPrefs(); // ★ v9.93 : persister l'état ON/OFF
                },
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 220),
                  padding: const EdgeInsets.symmetric(
                      horizontal: 12, vertical: 7),
                  decoration: BoxDecoration(
                    color: _filtresActifs
                        ? const Color(0xFF4CAF7D).withValues(alpha: 0.18)
                        : const Color(0xFFEF5350).withValues(alpha: 0.15),
                    borderRadius: BorderRadius.circular(18),
                    border: Border.all(
                      color: _filtresActifs
                          ? const Color(0xFF4CAF7D).withValues(alpha: 0.7)
                          : const Color(0xFFEF5350).withValues(alpha: 0.5),
                      width: 1.5,
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        _filtresActifs
                            ? Icons.toggle_on
                            : Icons.toggle_off,
                        color: _filtresActifs
                            ? const Color(0xFF4CAF7D)
                            : const Color(0xFFEF5350),
                        size: 17,
                      ),
                      const SizedBox(width: 4),
                      Text(
                        _filtresActifs ? 'ON' : 'OFF',
                        style: TextStyle(
                            color: _filtresActifs
                                ? const Color(0xFF4CAF7D)
                                : const Color(0xFFEF5350),
                            fontSize: 13,
                            fontWeight: FontWeight.bold),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),

          // ★ Bug 1 fix : Chips filtres actifs sur PLUSIEURS LIGNES (Wrap)
          if (hasFiltres && _filtresActifs) ...[
            const SizedBox(height: 8),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 2),
              child: Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  if (_confianceMin > 0)
                    _buildFiltreChip('≥ $_confianceMin% confiance',
                        const Color(0xFF00E5FF),
                        onRemove: () => setState(() {
                          _confianceMin = 0;
                          _confianceCtrl.text = '0';
                          _sauvegarderPrefs();
                        })),
                  ..._selectedTypesParis.map((t) => _buildFiltreChip(
                      t, const Color(0xFFFFD700),
                      onRemove: () => setState(() {
                        _selectedTypesParis.remove(t);
                        _sauvegarderPrefs();
                      }))),
                  ..._selectedHippodromes.map((h) => _buildFiltreChip(
                      h, const Color(0xFF4CAF7D),
                      onRemove: () => setState(() {
                        _selectedHippodromes.remove(h);
                        _sauvegarderPrefs();
                      }))),
                  ..._selectedDisciplines.map((d) => _buildFiltreChip(
                      d, const Color(0xFF7C4DFF),
                      onRemove: () => setState(() {
                        _selectedDisciplines.remove(d);
                        _sauvegarderPrefs();
                      }))),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  // ── BANDEAU filtres actifs : message contextuel uniquement ──────────
  // Les chips sont maintenant dans _buildHeader (Wrap multi-lignes)
  Widget _buildBandeauFiltres() {
    final hasFiltres = _nbFiltresActifs > 0;
    if (!hasFiltres) return const SizedBox.shrink();

    return AnimatedContainer(
      duration: const Duration(milliseconds: 250),
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
      color: _filtresActifs
          ? const Color(0xFF7C4DFF).withValues(alpha: 0.07)
          : const Color(0xFFEF5350).withValues(alpha: 0.06),
      child: Row(
        children: [
          Text(
            _filtresActifs ? '🤖' : '⏸️',
            style: const TextStyle(fontSize: 13),
          ),
          const SizedBox(width: 7),
          Expanded(
            child: Text(
              _filtresActifs
                  ? 'Filtres actifs — $_totalCourses course${_totalCourses != 1 ? 's' : ''} sur ${_allCoursesWithPartants.length} correspondent'
                  : 'Filtres désactivés — toutes les ${_allCoursesWithPartants.length} courses affichées',
              style: TextStyle(
                color: _filtresActifs
                    ? const Color(0xFF7C4DFF).withValues(alpha: 0.9)
                    : const Color(0xFFEF5350).withValues(alpha: 0.8),
                fontSize: 11,
                fontWeight: FontWeight.w600,
              ),
              overflow: TextOverflow.ellipsis,
            ),
          ),
          GestureDetector(
            onTap: _resetFiltres,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
              decoration: BoxDecoration(
                color: const Color(0xFFFF1744).withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: const Color(0xFFFF1744).withValues(alpha: 0.4)),
              ),
              child: const Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.filter_alt_off, color: Color(0xFFFF1744), size: 12),
                  SizedBox(width: 3),
                  Text('Reset',
                      style: TextStyle(
                          color: Color(0xFFFF1744),
                          fontSize: 11,
                          fontWeight: FontWeight.bold)),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }


  Widget _buildFiltreChip(String label, Color color, {required VoidCallback onRemove}) {
    return Container(
      margin: const EdgeInsets.only(right: 6),
      padding: const EdgeInsets.fromLTRB(9, 3, 5, 3),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.15),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: color.withValues(alpha: 0.5)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(label, style: TextStyle(color: color, fontSize: 12, fontWeight: FontWeight.w600)),
          const SizedBox(width: 4),
          GestureDetector(
            onTap: onRemove,
            child: Icon(Icons.close, color: color.withValues(alpha: 0.7), size: 14),
          ),
        ],
      ),
    );
  }

  // ── BODY ──────────────────────────────────────────────────────────
  Widget _buildBody() {
    if (_loading) {
      return const Center(child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          CircularProgressIndicator(color: Color(0xFF7C4DFF)),
          SizedBox(height: 14),
          Text('Analyse IA en cours...', style: TextStyle(color: Colors.white54, fontSize: 15)),
          SizedBox(height: 6),
          Text('Calcul des scores multi-critères', style: TextStyle(color: Colors.white30, fontSize: 13)),
        ],
      ));
    }
    if (_error != null) {
      return Center(child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const Icon(Icons.wifi_off, color: Color(0xFFEF5350), size: 44),
          const SizedBox(height: 12),
          const Text('Impossible de charger les données', style: TextStyle(color: Colors.white)),
          const SizedBox(height: 16),
          ElevatedButton.icon(
            onPressed: () => _charger(refresh: true),
            icon: const Icon(Icons.refresh),
            label: const Text('Réessayer'),
            style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF7C4DFF)),
          ),
        ],
      ));
    }
    if (_coursesAvecPartants.isEmpty) {
      final filtrageActif = _nbFiltresActifs > 0;
      return Center(child: SingleChildScrollView(primary: false, child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Text(filtrageActif ? '🔎' : '🤖', style: const TextStyle(fontSize: 48)),
          const SizedBox(height: 12),
          Text(
            filtrageActif ? 'Aucune course ne correspond' : 'Aucun conseil disponible',
            style: const TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 6),
          Text(
            filtrageActif
                ? 'Essayez d\'élargir vos filtres ou de les réinitialiser.'
                : 'Les partants ne sont pas encore publiés.',
            style: const TextStyle(color: Colors.white38, fontSize: 14),
            textAlign: TextAlign.center,
          ),
          if (filtrageActif) ...[
            const SizedBox(height: 16),
            ElevatedButton.icon(
              onPressed: _resetFiltres,
              icon: const Icon(Icons.filter_alt_off, size: 16),
              label: const Text('Voir toutes les courses'),
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF7C4DFF),
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
              ),
            ),
          ],
        ],
      )));
    }

    void ouvrirPari(ZtCourse course, ZtReunion reunion) {
      try {
        context.read<PmuProvider>();
        context.read<DataRefreshService>();
        showBetSheet(
          context,
          reunion: reunion,
          course: course,
          alertService: AlertService.instance,
          onBetPlaced: () => context.read<NavigationNotifier>().goTo(6),
        );
      } catch (e) {
        debugPrint('[Conseils] Parier erreur: $e');
      }
    }

    final courses = _coursesAvecPartants;

    return ColoredBox(
      color: const Color(0xFF0D1B2A),
      child: ListView.builder(
        physics: const ClampingScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(14, 4, 14, 100),
        itemCount: courses.length,
        itemBuilder: (ctx, i) {
          final item = courses[i];
          final terminee = item.course.heureDateTime.isBefore(DateTime.now());
          final sansCote = item.course.partants.isNotEmpty &&
              item.course.partants.every((p) => p.coteDecimale >= 99);
          try {
            // ★ É11 — MUTUALISATION : la décision est résolue UNE fois ici et
            //   transmise à la carte. Auparavant, `_getTypePariPourCourse`
            //   (filtre) et `_ConseilCard.build` (affichage) appelaient chacun
            //   `deciderOuLire` pour la MÊME course : deux lectures de fiche
            //   T0, ou deux cascades complètes, pour un seul rendu.
            return _ConseilCard(
              course: item.course,
              reunion: item.reunion,
              rang: i + 1,
              decision: deciderOuLire(course: item.course),
              cotesDisponibles: !sansCote,
              onTap: () => Navigator.push(ctx, MaterialPageRoute(
                builder: (_) => CourseDetailScreen(course: item.course, reunion: item.reunion),
              )),
              onBet: terminee ? null : () => ouvrirPari(item.course, item.reunion),
            );
          } catch (e, stack) {
            debugPrint('ERREUR CONSEIL CARD #$i');
            debugPrint('Course: ${item.course.nom}');
            debugPrint('$e');
            debugPrint('$stack');
            return Container(
              height: 120,
              margin: const EdgeInsets.symmetric(vertical: 8),
              decoration: BoxDecoration(
                color: Colors.red.withValues(alpha: 0.2),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Center(
                child: Text(
                  'Erreur carte ${item.course.nom}',
                  style: const TextStyle(color: Colors.white),
                ),
              ),
            );
          }
        },
      ),
    );
  }

  // ── PANNEAU FILTRES (Bottom Sheet) ────────────────────────────────
  void _ouvrirPanneauFiltres() {
    // Copies de travail pour ne valider qu'au "Appliquer"
    final tmpTypes  = Set<String>.from(_selectedTypesParis);
    final tmpHipps  = Set<String>.from(_selectedHippodromes);
    final tmpDiscs  = Set<String>.from(_selectedDisciplines);
    int tmpConf     = _confianceMin;
    final confCtrl  = TextEditingController(text: tmpConf == 0 ? '0' : '$tmpConf');

    final hippodromes = _hippodromesDisponibles;
    final disciplines = _disciplinesDisponibles;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModal) {
          int nbResultats = _allCoursesWithPartants.where((item) {
            final typePari = _getTypePariPourCourse(item.course);
            final score    = item.course.partantsParRangIA.isNotEmpty
                ? item.course.partantsParRangIA.first.scoreIA : 0.0;
            final hippo    = item.reunion.lieu.toUpperCase();
            final disc     = normaliserDisciplineUI(item.reunion.discipline); // ★ v10.53
            if (tmpTypes.isNotEmpty && !tmpTypes.contains(typePari)) return false;
            if (tmpConf > 0 && score < tmpConf)                      return false;
            if (tmpHipps.isNotEmpty && !tmpHipps.contains(hippo))    return false;
            if (tmpDiscs.isNotEmpty && !tmpDiscs.contains(disc))     return false;
            return true;
          }).length;

          // ★ v10.29 : hauteur max = 90% de l'écran, avec scroll garanti
          final screenH = MediaQuery.of(ctx).size.height;
          return Container(
            margin: const EdgeInsets.only(top: 60),
            height: screenH * 0.90,
            decoration: const BoxDecoration(
              color: Color(0xFF111F30),
              borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.max,
              children: [
                // Poignée
                Container(
                  margin: const EdgeInsets.only(top: 10, bottom: 6),
                  width: 40, height: 4,
                  decoration: BoxDecoration(
                    color: Colors.white24,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
                // Titre
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 4, 20, 12),
                  child: Row(
                    children: [
                      const Icon(Icons.tune, color: Color(0xFF7C4DFF), size: 20),
                      const SizedBox(width: 8),
                      const Text('Mes filtres',
                          style: TextStyle(color: Colors.white, fontSize: 17, fontWeight: FontWeight.bold)),
                      const Spacer(),
                      TextButton(
                        onPressed: () {
                          setModal(() {
                            tmpTypes.clear(); tmpHipps.clear(); tmpDiscs.clear();
                            tmpConf = 0; confCtrl.text = '0';
                          });
                        },
                        child: const Text('Réinitialiser', style: TextStyle(color: Color(0xFFFF5252), fontSize: 13)),
                      ),
                    ],
                  ),
                ),
                Divider(color: Colors.white.withValues(alpha: 0.08), height: 1),

                // Contenu scrollable — v10.29 : Expanded garantit le scroll
                Expanded(
                  child: SingleChildScrollView(
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: const EdgeInsets.fromLTRB(20, 14, 20, 8),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [

                        // ── 1. TYPE DE PARIS ─────────────────────────────
                        _sectionTitre('1. Type de Paris', '🎲'),
                        const SizedBox(height: 8),
                        Wrap(
                          spacing: 8, runSpacing: 8,
                          children: _filtresParis.map((item) {
                            final (label, icon, color) = item;
                            final sel = tmpTypes.contains(label);
                            return GestureDetector(
                              onTap: () => setModal(() {
                                if (sel) {
                                  tmpTypes.remove(label);
                                } else {
                                  tmpTypes.add(label);
                                }
                              }),
                              child: _chip(label: '$icon $label', color: color, selected: sel),
                            );
                          }).toList(),
                        ),
                        const SizedBox(height: 18),

                        // ── 2. CONFIANCE IA MIN ──────────────────────────
                        _sectionTitre('2. Confiance IA minimale', '📊'),
                        const SizedBox(height: 8),
                        Row(
                          children: [
                            SizedBox(
                              width: 90,
                              child: TextField(
                                controller: confCtrl,
                                keyboardType: TextInputType.number,
                                inputFormatters: [
                                  FilteringTextInputFormatter.digitsOnly,
                                  _RangeInputFormatter(0, 99),
                                ],
                                style: const TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.bold),
                                decoration: InputDecoration(
                                  hintText: '0',
                                  hintStyle: TextStyle(color: Colors.white30),
                                  suffixText: '%',
                                  suffixStyle: const TextStyle(color: Color(0xFF00E5FF), fontSize: 16),
                                  filled: true,
                                  fillColor: const Color(0xFF1A2F3D),
                                  contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                                  border: OutlineInputBorder(
                                    borderRadius: BorderRadius.circular(12),
                                    borderSide: BorderSide.none,
                                  ),
                                  enabledBorder: OutlineInputBorder(
                                    borderRadius: BorderRadius.circular(12),
                                    borderSide: BorderSide(color: Colors.white.withValues(alpha: 0.12)),
                                  ),
                                  focusedBorder: OutlineInputBorder(
                                    borderRadius: BorderRadius.circular(12),
                                    borderSide: const BorderSide(color: Color(0xFF00E5FF), width: 1.5),
                                  ),
                                ),
                                onChanged: (v) {
                                  final val = int.tryParse(v) ?? 0;
                                  setModal(() => tmpConf = val);
                                },
                              ),
                            ),
                            const SizedBox(width: 14),
                            Expanded(
                              child: Text(
                                tmpConf == 0
                                    ? 'Pas de filtre confiance — toutes les courses'
                                    : 'Courses avec ≥ $tmpConf% de confiance IA',
                                style: TextStyle(
                                    color: tmpConf > 0
                                        ? const Color(0xFF00E5FF)
                                        : Colors.white38,
                                    fontSize: 13),
                              ),
                            ),
                          ],
                        ),
                        // Raccourcis rapides
                        const SizedBox(height: 8),
                        Wrap(
                          spacing: 8,
                          children: [50, 65, 75, 80, 85].map((v) {
                            final sel = tmpConf == v;
                            return GestureDetector(
                              onTap: () => setModal(() {
                                tmpConf = sel ? 0 : v;
                                confCtrl.text = sel ? '0' : '$v';
                              }),
                              child: _chip(label: '≥ $v%', color: const Color(0xFF00E5FF), selected: sel, small: true),
                            );
                          }).toList(),
                        ),
                        const SizedBox(height: 18),

                        // ── 3. HIPPODROME ────────────────────────────────
                        _sectionTitre('3. Hippodrome', '🏟️'),
                        const SizedBox(height: 8),
                        hippodromes.isEmpty
                            ? Text('Aucun hippodrome disponible', style: TextStyle(color: Colors.white38, fontSize: 13))
                            : Wrap(
                                spacing: 8, runSpacing: 8,
                                children: hippodromes.map((h) {
                                  final sel = tmpHipps.contains(h);
                                  return GestureDetector(
                                    onTap: () => setModal(() {
                                      if (sel) {
                                        tmpHipps.remove(h);
                                      } else {
                                        tmpHipps.add(h);
                                      }
                                    }),
                                    child: _chip(label: h, color: const Color(0xFF4CAF7D), selected: sel),
                                  );
                                }).toList(),
                              ),
                        const SizedBox(height: 18),

                        // ── 4. DISCIPLINE ────────────────────────────────
                        _sectionTitre('4. Discipline', '🎠'),
                        const SizedBox(height: 8),
                        disciplines.isEmpty
                            ? Text('Aucune discipline disponible', style: TextStyle(color: Colors.white38, fontSize: 13))
                            : Wrap(
                                spacing: 8, runSpacing: 8,
                                children: disciplines.map((d) {
                                  final sel = tmpDiscs.contains(d);
                                  return GestureDetector(
                                    onTap: () => setModal(() {
                                      if (sel) {
                                        tmpDiscs.remove(d);
                                      } else {
                                        tmpDiscs.add(d);
                                      }
                                    }),
                                    child: _chip(label: d, color: const Color(0xFF7C4DFF), selected: sel),
                                  );
                                }).toList(),
                              ),
                        const SizedBox(height: 24),
                      ],
                    ),
                  ),
                ),

                // ── Bouton Appliquer ─────────────────────────────────
                Divider(color: Colors.white.withValues(alpha: 0.08), height: 1),
                Padding(
                  padding: EdgeInsets.fromLTRB(20, 12, 20,
                      16 + MediaQuery.of(ctx).padding.bottom),
                  child: Row(
                    children: [
                      // Compteur en temps réel
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                        decoration: BoxDecoration(
                          color: const Color(0xFF1A2F3D),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: Colors.white.withValues(alpha: 0.12)),
                        ),
                        child: Text(
                          '$nbResultats course${nbResultats > 1 ? 's' : ''}',
                          style: const TextStyle(color: Colors.white70, fontSize: 14, fontWeight: FontWeight.bold),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: ElevatedButton(
                          onPressed: () {
                            setState(() {
                              _selectedTypesParis  .clear(); _selectedTypesParis  .addAll(tmpTypes);
                              _selectedHippodromes .clear(); _selectedHippodromes .addAll(tmpHipps);
                              _selectedDisciplines .clear(); _selectedDisciplines .addAll(tmpDiscs);
                              _confianceMin = tmpConf;
                              _confianceCtrl.text = tmpConf == 0 ? '0' : '$tmpConf';
                            });
                            _sauvegarderPrefs();
                            Navigator.pop(ctx);
                          },
                          style: ElevatedButton.styleFrom(
                            backgroundColor: const Color(0xFF7C4DFF),
                            foregroundColor: Colors.white,
                            padding: const EdgeInsets.symmetric(vertical: 13),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                          ),
                          child: Text(
                            'Appliquer ($nbResultats)',
                            style: const TextStyle(fontSize: 15, fontWeight: FontWeight.bold),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  Widget _sectionTitre(String titre, String emoji) {
    return Row(
      children: [
        Text(emoji, style: const TextStyle(fontSize: 16)),
        const SizedBox(width: 8),
        Text(titre,
            style: const TextStyle(color: Colors.white, fontSize: 14, fontWeight: FontWeight.bold)),
      ],
    );
  }

  Widget _chip({
    required String label,
    required Color color,
    required bool selected,
    bool small = false,
  }) {
    return Container(
      padding: EdgeInsets.symmetric(horizontal: small ? 10 : 13, vertical: small ? 4 : 7),
      decoration: BoxDecoration(
        color: selected ? color.withValues(alpha: 0.22) : const Color(0xFF1A2F3D),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: selected ? color : Colors.white.withValues(alpha: 0.15),
          width: selected ? 1.5 : 1.0,
        ),
      ),
      child: Text(label,
          style: TextStyle(
              color: selected ? color : Colors.white54,
              fontSize: small ? 12 : 13,
              fontWeight: selected ? FontWeight.bold : FontWeight.normal)),
    );
  }
}

// ── Formatter pour limiter la valeur entre min et max ────────────────
class _RangeInputFormatter extends TextInputFormatter {
  final int min, max;
  _RangeInputFormatter(this.min, this.max);
  @override
  TextEditingValue formatEditUpdate(TextEditingValue old, TextEditingValue newVal) {
    if (newVal.text.isEmpty) return newVal;
    final v = int.tryParse(newVal.text);
    if (v == null) return old;
    if (v < min) return newVal.copyWith(text: '$min');
    if (v > max) return newVal.copyWith(text: '$max');
    return newVal;
  }
}

// ──────────────────────────────────────────────────────────────────────────────
// CARTE CONSEIL
// ──────────────────────────────────────────────────────────────────────────────
class _ConseilCard extends StatelessWidget {
  final ZtCourse course;
  final ZtReunion reunion;
  final int rang;
  final VoidCallback onTap;
  final VoidCallback? onBet;
  final bool cotesDisponibles;

  /// ★ É11 — la décision DÉJÀ résolue par l'appelant.
  ///
  /// `null` ⇒ la carte la résout elle-même (repli sur un appelant qui ne
  /// l'aurait pas fournie). Un appelant qui la fournit évite une SECONDE
  /// résolution pour la même course.
  final DecisionCourse? decision;

  const _ConseilCard({
    required this.course,
    required this.reunion,
    required this.rang,
    required this.onTap,
    this.onBet,
    this.cotesDisponibles = true,
    this.decision,
  });

  @override
  Widget build(BuildContext context) {
    final nbSelectionAffiche = course.isQuinte ? 5 : (course.isQuarte ? 4 : 3);
    final top3 = course.partantsParRangIA.take(nbSelectionAffiche).toList();
    final top1 = top3.isNotEmpty ? top3.first : null;
    if (top1 == null) return const SizedBox();

    final score = top1.scoreIA;
    final confianceColor = score >= 80
        ? const Color(0xFF00E676)
        : score >= 65
            ? const Color(0xFFFFEA00)
            : score >= 50
                ? const Color(0xFFFF6D00)
                : const Color(0xFFFF1744);
    final confianceLabel = score >= 80 ? 'HAUTE' : score >= 65 ? 'BONNE' : score >= 50 ? 'MOY.' : 'FAIBLE';

    // ⚠️ `ecart12` / `estEcartFaible` survivent à la suppression de la seconde
    //    cascade : ils n'alimentent AUCUNE décision, seulement l'avertissement
    //    « favori peu marqué » plus bas. Les laisser disparaître aurait retiré
    //    une information d'écart, ce qui n'est pas le but du raccordement.
    final double score2 = course.partantsParRangIA.length >= 2
        ? course.partantsParRangIA[1].scoreIA
        : 0.0;
    final double ecart12 = score - score2;
    final bool estEcartFaible = !course.isQuinte && ecart12 < 10 && score < 80;

    // ══════════════════════════════════════════════════════════════════════
    //  ★ BLOC 2 / CONSEILS IA — LA SECONDE CASCADE CONCURRENTE EST RETIRÉE.
    //
    //  DÉFAUT MESURÉ, ET IL ÉTAIT RÉEL
    //  ───────────────────────────────
    //  Ce widget ré-implémentait LOCALEMENT l'ordre complet de la cascade,
    //  avec les littéraux 75 / 60 / 55 / 45 / 80 / 65 / 50 / 35 — c'est-à-dire
    //  les valeurs d'USINE des seuils adaptatifs, recopiées. Deux conséquences
    //  mesurables, toutes deux déjà constatées sur cette même page :
    //
    //    · le badge affiché ignorait les seuils APPRIS, alors que le FILTRE de
    //      la même page (`_getTypePariPourCourse`) les respecte depuis son
    //      raccordement à `cascadeRecommandation` : une course pouvait donc
    //      être filtrée comme « Couplé Gagnant » et affichée « Tiercé » ;
    //    · il ignorait aussi l'arbitrage D4, donc il pouvait afficher un pari
    //      que la décision réelle avait ABSTENU — l'écran affirmait alors
    //      l'inverse de ce que le moteur avait décidé.
    //
    //  CE QUI LE REMPLACE, ET RIEN DE PLUS
    //  ───────────────────────────────────
    //  La décision RÉELLE, par le point d'entrée unique des consommateurs
    //  d'affichage (`deciderOuLire`) : fiche T0 si elle existe, décision de
    //  l'instant sinon. C'est la MÊME source que le filtre, donc les deux ne
    //  peuvent plus diverger. Aucun seuil, aucun score, aucune formule n'est
    //  modifié : on cesse seulement de reproduire une seconde fois l'ordre de
    //  la cascade.
    // ══════════════════════════════════════════════════════════════════════
    // ★ É11 — la décision transmise par l'appelant est employée TELLE QUELLE ;
    //   le repli n'existe que pour un appelant qui ne l'aurait pas fournie.
    //   Aucune modification de la décision : c'est la MÊME que celle du filtre.
    final DecisionCourse decision = this.decision ?? deciderOuLire(course: course);
    final String typePari = decision.recommandation.typePari;

    // ══════════════════════════════════════════════════════════════════════
    //  ★ É10-L3-11 / §4 DU DOSSIER FABLE — ADAPTATION D'AFFICHAGE
    //
    //  PRESCRIPTION (dossier Fable, §4, ligne « IA interactive ») :
    //    « afficher `p` et `P_B` en pourcentage, jamais le score comme une
    //      probabilité ; employer le vocabulaire du tableau de D3. »
    //
    //  CE QUI EST FAIT ICI, ET RIEN DE PLUS
    //  ───────────────────────────────────
    //  ① `p` (probabilité de VICTOIRE) et `P_B` (probabilité de PAIEMENT du
    //     pari) sont affichés EN POURCENTAGE, par
    //     `presentation_probabilites_ia.dart`, qui est le seul endroit du
    //     dépôt où une probabilité devient un pourcentage.
    //  ② le score du favori est désormais affiché en POINTS, et non plus
    //     « 88 % » : c'était la confusion exacte que le §4 interdit.
    //  ③ le motif d'abstention ou d'indisponibilité est affiché quand il
    //     existe, avec SON libellé — jamais un vide muet.
    //
    //  TEMPORALITÉ — §3 DE L'ARBITRAGE
    //  ───────────────────────────────
    //  Une décision LUE à T0 (`decision.estLueT0`) n'a PAS conservé sa
    //  distribution : `IaPronostic` porte `scoresIA` et `typePariConseille`,
    //  jamais la table de calibration du jour-là. On affiche donc
    //  l'INDISPONIBILITÉ MOTIVÉE — jamais `p` et `P_B` recalculées avec les
    //  paramètres d'aujourd'hui, ce qui décrirait une décision qui n'a pas eu
    //  lieu. Une décision d'INSTANT, elle, s'appuie sur la distribution
    //  réellement produite à cet instant.
    //
    //  Aucun seuil, aucune mise, aucun apprentissage, aucune formule n'est
    //  touché. `probabilitesDecisionnelles` reste le SEUL producteur ;
    //  `presentation_probabilites_ia.dart` ne calcule rien et n'importe aucun
    //  module de recalage (R-13.1 intacte).
    // ══════════════════════════════════════════════════════════════════════
    final PresentationProbabilites presentation = decision.estLueT0
        ? presenterSansDistributionConservee(scorePoints: score)
        : () {
            final ContexteD4? ctx = contexteD4PourCourse(course);
            if (ctx == null) {
              // Seuils D4 désactivés : D4 ne participe pas, et aucune
              // distribution n'est alors produite pour l'affichage.
              return presenterSansDistributionConservee(scorePoints: score);
            }
            return presenterProbabilites(
              probabilites: ctx.probabilites,
              typePari: typePari,
              scorePoints: score,
            );
          }();

    final String iconPari = switch (typePari) {
      'Quinté+' => '⭐',
      'Quarté+' => '4️⃣',
      'Tiercé' => '3️⃣',
      'Couplé Gagnant' => '💑',
      'Couplé Placé' => '💑🎯',
      'Simple Gagnant' => '🏆',
      'Gagnant+Placé' => '🎯🏆',
      'Simple Placé' => '🎯',
      _ => '👁️',
    };
    // Le sous-titre DIT d'où vient la décision. Une abstention D4 porte son
    // motif complet : la remplacer par un texte générique rendrait une
    // abstention motivée indistinguable d'une panne.
    final String sousTitrePari = decision.estLueT0
        ? 'Décision enregistrée au départ (T0)'
        : (decision.recommandation.conseil.isNotEmpty
            ? decision.recommandation.conseil.split('\n').first
            : '');

    return GestureDetector(
      onTap: onTap,
      child: Container(
        margin: const EdgeInsets.only(bottom: 14),
        decoration: BoxDecoration(
          color: const Color(0xFF1A2F3D),
          borderRadius: BorderRadius.circular(16),
          boxShadow: [
            BoxShadow(color: Colors.black.withValues(alpha: 0.3), blurRadius: 6, offset: const Offset(0, 2)),
          ],
          border: Border.all(
            color: course.isQuinte
                ? const Color(0xFFFFD700).withValues(alpha: 0.5)
                : confianceColor.withValues(alpha: 0.25),
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // En-tête
            Container(
              padding: const EdgeInsets.fromLTRB(14, 12, 14, 10),
              decoration: BoxDecoration(
                color: course.isQuinte
                    ? const Color(0xFFFFD700).withValues(alpha: 0.08)
                    : confianceColor.withValues(alpha: 0.06),
                borderRadius: const BorderRadius.vertical(top: Radius.circular(14)),
              ),
              child: Row(
                children: [
                  Text(course.typeIcon, style: const TextStyle(fontSize: 18)),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            if (course.isQuinte)
                              Container(
                                margin: const EdgeInsets.only(right: 5),
                                padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                                decoration: BoxDecoration(
                                  color: const Color(0xFFFFD700).withValues(alpha: 0.2),
                                  borderRadius: BorderRadius.circular(4),
                                ),
                                child: const Text('QUINTÉ+',
                                    style: TextStyle(color: Color(0xFFFFD700), fontSize: 10, fontWeight: FontWeight.bold)),
                              ),
                            Expanded(
                              child: Text(course.nom,
                                  style: const TextStyle(color: Colors.white, fontSize: 14, fontWeight: FontWeight.bold),
                                  maxLines: 1, overflow: TextOverflow.ellipsis),
                            ),
                          ],
                        ),
                        Text('${reunion.lieu} • ${course.heure} • ${course.distanceAffichee}',
                            style: TextStyle(color: Colors.white.withValues(alpha: 0.5), fontSize: 11)),
                      ],
                    ),
                  ),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                        decoration: BoxDecoration(
                          color: confianceColor.withValues(alpha: 0.15),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Text(confianceLabel,
                            style: TextStyle(color: confianceColor, fontSize: 10, fontWeight: FontWeight.bold)),
                      ),
                      const SizedBox(height: 2),
                      // ★ É10-L3-11 — le score est une NOTE, en POINTS.
                      //   Il s'affichait « 88 % », c'est-à-dire comme une
                      //   probabilité : exactement la confusion que le §4 du
                      //   dossier Fable interdit. L'unité vient désormais de
                      //   `presentation_probabilites_ia.dart`.
                      Text('${score.round()} $kUniteScoreIa',
                          style: TextStyle(color: confianceColor, fontSize: 14, fontWeight: FontWeight.bold)),
                    ],
                  ),
                  FavoriButton(
                    numR:       int.tryParse(reunion.code.replaceAll('R', '')) ?? 1,
                    numC:       course.numCourse,
                    nomCourse:  course.nom,
                    hippodrome: reunion.lieu,
                    scoreIA:    score,
                    heure:      course.heure,
                    distance:   course.distance,
                    prix:       course.prix,
                    size: 22,
                  ),
                ],
              ),
            ),

            Padding(
              padding: const EdgeInsets.fromLTRB(14, 10, 14, 14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Top 3 IA
                  Row(
                    children: top3.asMap().entries.map((e) {
                      const medals = ['🥇', '🥈', '🥉'];
                      final medal = e.key < medals.length ? medals[e.key] : '${e.key + 1}.';
                      final medalColor = e.key < 3
                          ? [const Color(0xFFFFD700), const Color(0xFFC0C0C0), const Color(0xFFCD7F32)][e.key]
                          : const Color(0xFF7C4DFF);
                      final p = e.value;
                      return Expanded(
                        child: Container(
                          margin: EdgeInsets.only(right: e.key < 2 ? 6 : 0),
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 9),
                          decoration: BoxDecoration(
                            color: medalColor.withValues(alpha: 0.07),
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(color: medalColor.withValues(alpha: 0.2)),
                          ),
                          child: Column(
                            children: [
                              Text(medal, style: const TextStyle(fontSize: 14)),
                              Text('N°${p.numero}',
                                  style: TextStyle(color: medalColor, fontSize: 13, fontWeight: FontWeight.bold)),
                              Text(p.nom.split(' ').first,
                                  style: const TextStyle(color: Colors.white60, fontSize: 11),
                                  maxLines: 1, overflow: TextOverflow.ellipsis),
                              // ★ v10.24 : Score de forme récente
                              Row(
                                mainAxisAlignment: MainAxisAlignment.center,
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Text('${p.scoreIA.round()}pts',
                                      style: const TextStyle(color: Colors.white30, fontSize: 11)),
                                  const SizedBox(width: 3),
                                  _buildFormeBadge(p.tendanceForme),
                                ],
                              ),
                            ],
                          ),
                        ),
                      );
                    }).toList(),
                  ),
                  const SizedBox(height: 8),

                  // Badge écart faible
                  if (estEcartFaible) ...[
                    Container(
                      margin: const EdgeInsets.only(bottom: 6),
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                      decoration: BoxDecoration(
                        color: const Color(0xFFFF6D00).withValues(alpha: 0.13),
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: const Color(0xFFFF6D00).withValues(alpha: 0.45)),
                      ),
                      child: Row(
                        children: [
                          const Text('⚠️', style: TextStyle(fontSize: 13)),
                          const SizedBox(width: 6),
                          Expanded(
                            child: Text(
                              'Écart faible (${ecart12.round()} pts) — favori peu marqué, pari risqué',
                              style: const TextStyle(color: Color(0xFFFF6D00), fontSize: 11, fontWeight: FontWeight.w600),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],

                  // Recommandation
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                    decoration: BoxDecoration(
                      color: confianceColor.withValues(alpha: 0.10),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Row(
                      children: [
                        Text(iconPari, style: const TextStyle(fontSize: 16)),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              // ★ v10.30 : badge cliquable global
                        TypePariBadge(
                          type:      typePari,
                          numeros:   course.partantsParRangIA
                              .take(() { switch (typePari) { case 'Quinté+': return 5; case 'Quarté+': return 4; case 'Tiercé': return 3; case 'Couplé Gagnant': case 'Couplé Placé': return 2; default: return 1; } }())
                              .map((p) => p.numero).toList(),
                          nomFavori: course.partantsParRangIA.isNotEmpty
                              ? course.partantsParRangIA.first.nom
                              : null,
                        ),
                              if (sousTitrePari.isNotEmpty)
                                Text(sousTitrePari,
                                    style: TextStyle(color: confianceColor.withValues(alpha: 0.7), fontSize: 11)),
                            ],
                          ),
                        ),
                        if (course.pronosticZt.isNotEmpty)
                          Text('ZT: ${course.pronosticZt.take(3).join("-")}',
                              style: const TextStyle(color: Colors.white38, fontSize: 11)),
                      ],
                    ),
                  ),

                  // ★ É10-L3-11 — LES DEUX PROBABILITÉS DU §4, EN POURCENTAGE.
                  //
                  //   `p` = probabilité de VICTOIRE, `P_B` = probabilité de
                  //   PAIEMENT du pari. Deux grandeurs DISTINCTES, affichées
                  //   séparément : les fondre en un « taux de réussite »
                  //   reproduirait l'erreur de vocabulaire soldée par ARB-A11.
                  //
                  //   Quand elles ne sont pas disponibles, le MOTIF est affiché
                  //   à leur place : une abstention motivée ne doit jamais
                  //   ressembler à une panne, ni à un « 0 % ».
                  if (presentation.aQuelqueChose) ...[
                    const SizedBox(height: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 12, vertical: 8),
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.04),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(
                            color: Colors.white.withValues(alpha: 0.08)),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          if (presentation.probabiliteVictoire != null)
                            _ligneProbabilite(
                              presentation.probabiliteVictoire!,
                              const Color(0xFF4CAF7D),
                            ),
                          if (presentation.probabilitePaiement != null) ...[
                            const SizedBox(height: 4),
                            _ligneProbabilite(
                              presentation.probabilitePaiement!,
                              confianceColor,
                            ),
                          ],
                          if (presentation.motifIndisponibilite != null) ...[
                            const SizedBox(height: 4),
                            Text(
                              'ⓘ ${presentation.motifIndisponibilite!}',
                              style: const TextStyle(
                                  color: Colors.orangeAccent,
                                  fontSize: 10.5,
                                  height: 1.3),
                            ),
                          ],
                          const SizedBox(height: 3),
                          Text(
                            presentation.vocabulaireComplet
                                ? 'Probabilités calibrées : elles ne modifient '
                                    'ni le score, ni les seuils, ni la mise.'
                                : 'Score IA en points ; probabilités en '
                                    'pourcentage — deux grandeurs distinctes.',
                            style: const TextStyle(
                                color: Colors.white38, fontSize: 9.5),
                          ),
                        ],
                      ),
                    ),
                  ],

                  // Explication IA
                  if (top1.explicationIA.isNotEmpty) ...[
                    const SizedBox(height: 6),
                    Text(top1.explicationIA,
                        style: const TextStyle(color: Colors.white54, fontSize: 12, height: 1.4),
                        maxLines: 2, overflow: TextOverflow.ellipsis),
                  ],

                  // Bouton Parier
                  if (onBet != null) ...[
                    const SizedBox(height: 8),
                    SizedBox(
                      width: double.infinity,
                      child: !cotesDisponibles
                          ? Container(
                              padding: const EdgeInsets.symmetric(vertical: 10),
                              decoration: BoxDecoration(
                                color: const Color(0xFF1C2233),
                                borderRadius: BorderRadius.circular(10),
                                border: Border.all(color: const Color(0xFFFFB74D).withValues(alpha: 0.4)),
                              ),
                              child: const Row(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  Icon(Icons.warning_amber_rounded, color: Color(0xFFFFB74D), size: 15),
                                  SizedBox(width: 6),
                                  Text('Cotes indisponibles — Revenez 1h avant',
                                      style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: Color(0xFFFFB74D))),
                                ],
                              ),
                            )
                          : ElevatedButton.icon(
                              onPressed: onBet,
                              icon: const Icon(Icons.euro, size: 14),
                              label: const Text('Parier sur cette course',
                                  style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold)),
                              style: ElevatedButton.styleFrom(
                                backgroundColor: const Color(0xFF2E7D52),
                                foregroundColor: Colors.white,
                                padding: const EdgeInsets.symmetric(vertical: 10),
                                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                                elevation: 0,
                              ),
                            ),
                    ),
                  ],

                  // Arrivée réelle
                  Builder(builder: (_) {
                    final now = DateTime.now();
                    final isTerminee = course.heureDateTime.isBefore(now.subtract(const Duration(minutes: 90)));
                    return Padding(
                      padding: const EdgeInsets.only(top: 6),
                      child: ArriveReelleWidget(
                        courseKey: buildCourseKey(
                          reunionCode: reunion.code,
                          numCourse: course.numCourse,
                          dateStr: course.dateStr,
                        ),
                        isTerminee: isTerminee,
                        heureDepart: course.heureDateTime,
                        selectionIA: course.partantsParRangIA.take(5).map((p) => p.numero).toList(),
                      ),
                    );
                  }),

                  // ★ CHANTIER 56 / LOT 3 / É9 — LES DEUX PRONOSTICS.
                  //
                  //   Cette carte présentait déjà la sélection IA historique
                  //   (`top3`, le badge `TypePariBadge` et `ArriveReelleWidget`,
                  //   tous adossés à `partantsParRangIA` — ligne 1). Elle
                  //   présente désormais AUSSI les deux pronostics conservés,
                  //   avec leurs auras et le verrou T−10.
                  //
                  //   ── LA RÈGLE DE SÉLECTION EST CELLE DE CET ÉCRAN ──────────
                  //
                  //   `nbSelectionAffiche` (5 si Quinté+, 4 si Quarté+, 3 sinon)
                  //   est la règle historique, définie plus haut dans ce même
                  //   `build`. Elle est passée TELLE QUELLE : un Quinté+ affiche
                  //   cinq chevaux sur les DEUX lignes, sans plafond d'uniformité.
                  //
                  //   ⚠️ Aucun recalcul : la source commune partage le classement
                  //      complet entre tous les écrans de la même course (une
                  //      seule lecture SQLite — contre-épreuve C8).
                  //   ⚠️ `top3`, le badge, le sous-titre, l'explication IA, le
                  //      bouton Parier et l'arrivée réelle restent INCHANGÉS.
                  const SizedBox(height: 8),
                  Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: const Color(0xFF7C4DFF).withValues(alpha: 0.08),
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(
                        color: const Color(0xFF7C4DFF).withValues(alpha: 0.25),
                      ),
                    ),
                    child: LigneDoubleCompacte(
                      course: course,
                      reunion: reunion,
                      // Comparaison sur cinq rangs, indépendante du conseil.
                      nombreAffiche: 5,
                      taillePastille: 24,
                      afficherNoms: false,
                    ),
                  ),

                  // Numéros sélection
                  if (top3.length >= 2) ...[
                    const SizedBox(height: 6),
                    Row(
                      children: [
                        Text(
                          course.isQuinte ? 'Quinté+ : ' : (course.isQuarte ? 'Quarté+ : ' : 'Sélection : '),
                          style: const TextStyle(color: Colors.white30, fontSize: 12),
                        ),
                        ...top3.map((p) => Container(
                          margin: const EdgeInsets.only(right: 4),
                          width: 24, height: 24,
                          decoration: BoxDecoration(
                            color: const Color(0xFF7C4DFF).withValues(alpha: 0.15),
                            shape: BoxShape.circle,
                            border: Border.all(color: const Color(0xFF7C4DFF).withValues(alpha: 0.4)),
                          ),
                          child: Center(
                            child: Text(p.numero,
                                style: const TextStyle(color: Color(0xFF7C4DFF), fontSize: 11, fontWeight: FontWeight.bold)),
                          ),
                        )),
                        const Spacer(),
                        const Text('Analyse complète →', style: TextStyle(color: Colors.white24, fontSize: 11)),
                      ],
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ★ É10-L3-11 / §4 — une grandeur D3, rendue avec SON libellé et SON unité.
  //
  //   Le libellé et l'unité viennent de `presentation_probabilites_ia.dart` :
  //   ils ne sont pas recopiés ici. Conséquence mesurable : si le vocabulaire
  //   D3 changeait, un seul fichier serait à modifier, et aucune vue ne
  //   pourrait afficher un libellé concurrent.
  static Widget _ligneProbabilite(GrandeurAffichee g, Color couleur) => Row(
        children: [
          Expanded(
            child: Text(g.libelle,
                style: const TextStyle(color: Colors.white70, fontSize: 11)),
          ),
          Text(
            g.texte,
            style: TextStyle(
              color: couleur,
              fontSize: 12.5,
              fontWeight: FontWeight.bold,
              fontFeatures: const <FontFeature>[
                FontFeature.tabularFigures()
              ],
            ),
          ),
        ],
      );

  // ★ v10.24 : Badge de tendance de forme récente (📈/📉/➡️)
  static Widget _buildFormeBadge(TendanceForme forme) {
    switch (forme) {
      case TendanceForme.hausse:
        return const Text('📈', style: TextStyle(fontSize: 11));
      case TendanceForme.baisse:
        return const Text('📉', style: TextStyle(fontSize: 11));
      case TendanceForme.stable:
        return const Text('➡️', style: TextStyle(fontSize: 10));
      case TendanceForme.insuffisant:
        return const SizedBox.shrink();
    }
  }
}
