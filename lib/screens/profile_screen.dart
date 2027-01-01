import 'package:pronostic_hippique/widgets/adaptation/cadre_adaptatif.dart';
import 'dart:async' show unawaited; // ★ A14 : écriture non bloquante
import 'package:flutter/foundation.dart' show kDebugMode;
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:provider/provider.dart';
import '../providers/pmu_provider.dart';
import '../services/data_refresh_service.dart';
// ─── Onglets extraits ──────────────────────────────────────────────────────
import '../widgets/profile/profile_stats_tab.dart';
import '../widgets/profile/profile_historique_tab.dart';
import '../widgets/profile/profile_progression_tab.dart';
import '../widgets/profile/profile_profil_tab.dart';

// ─── Écran Tableau de bord / Profil ──────────────────────────────────────────

class ProfileScreen extends StatefulWidget {
  const ProfileScreen({super.key});

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen>
    with SingleTickerProviderStateMixin {
  late TabController _tabCtrl;

  // Filtre date (null = toutes les dates)
  DateTime? _dateDebut;
  DateTime? _dateFin;

  // ★ BLOC 3 / LOT 3 — A14 : LES DEUX BORNES DU FILTRE SONT PERSISTÉES.
  //
  //   ── LE DÉFAUT MESURÉ ────────────────────────────────────────────────
  //   La plage choisie vivait en mémoire seule : elle pilotait bien les
  //   quatre onglets, mais un redémarrage rendait TOUT l'historique — donc
  //   des chiffres (gains, ROI, taux) différents de ceux que l'utilisateur
  //   venait de lire, sans qu'aucun signal ne dise que le filtre était
  //   retombé à « toutes les dates ».
  //
  //   ── CE QUI EST ÉCRIT ─────────────────────────────────────────────────
  //   Les deux bornes, en ISO 8601, et RIEN d'autre. Aucune agrégation n'est
  //   mémorisée : les chiffres restent recalculés depuis les pronostics
  //   réels. Une plage incomplète (une seule borne) n'est jamais écrite :
  //   elle ne décrit aucune sélection, et la reconstituer serait une
  //   invention.
  static const String _keyFiltreDebut = 'profil_filtre_date_debut_v1';
  static const String _keyFiltreFin = 'profil_filtre_date_fin_v1';

  int _nbRefusFiltre = 0;
  int get nbRefusFiltre => _nbRefusFiltre;
  String? _derniereErreurFiltre;
  String? get derniereErreurFiltre => _derniereErreurFiltre;

  @override
  void initState() {
    super.initState();
    _tabCtrl = TabController(length: 4, vsync: this); // ★ Lot 3 : +Progression
    _chargerFiltre(); // ★ A14
  }

  /// Relit les deux bornes. Une plage inexploitable (date illisible, fin
  /// antérieure au début) laisse le filtre à « toutes les dates » : on ne
  /// ressuscite pas une sélection incohérente.
  Future<void> _chargerFiltre() async {
    final prefs = await SharedPreferences.getInstance();
    if (!mounted) return;
    final Object? debutBrut = prefs.get(_keyFiltreDebut);
    final Object? finBrute = prefs.get(_keyFiltreFin);
    final DateTime? debut =
        debutBrut is String ? DateTime.tryParse(debutBrut) : null;
    final DateTime? fin =
        finBrute is String ? DateTime.tryParse(finBrute) : null;
    if (debut == null || fin == null || fin.isBefore(debut)) return;
    setState(() {
      _dateDebut = debut;
      _dateFin = fin;
    });
  }

  /// Écrit les deux bornes, ou les efface quand le filtre est remis à
  /// « toutes les dates ». Rend `true` seulement si TOUTES les écritures ont
  /// été confirmées par le magasin ; un refus est compté, mémorisé et signalé
  /// — jamais avalé, jamais transformé en succès.
  Future<bool> _sauvegarderFiltre(DateTime? debut, DateTime? fin) async {
    final prefs = await SharedPreferences.getInstance();
    bool okDebut;
    bool okFin;
    if (debut == null || fin == null) {
      // Remise à zéro : les deux bornes disparaissent ensemble.
      final bool okSupprDebut = await prefs.remove(_keyFiltreDebut);
      final bool okSupprFin = await prefs.remove(_keyFiltreFin);
      okDebut = okSupprDebut;
      okFin = okSupprFin;
    } else {
      okDebut = await prefs.setString(_keyFiltreDebut, debut.toIso8601String());
      okFin = await prefs.setString(_keyFiltreFin, fin.toIso8601String());
    }
    final List<String> refusees = <String>[
      if (!okDebut) _keyFiltreDebut,
      if (!okFin) _keyFiltreFin,
    ];
    if (refusees.isEmpty) {
      _derniereErreurFiltre = null;
      return true;
    }
    _nbRefusFiltre++;
    _derniereErreurFiltre =
        'borne(s) de filtre NON mémorisée(s) : ${refusees.join(', ')} '
        '— au redémarrage le filtre repartira de la sélection précédente';
    if (kDebugMode) debugPrint('[Profil] ⚠️ $_derniereErreurFiltre');
    return false;
  }

  /// Un seul chemin pour changer la plage : l'état RAM et le disque sont
  /// mis à jour au même endroit, donc jamais désynchronisés.
  void _appliquerFiltre(DateTime? debut, DateTime? fin) {
    setState(() {
      _dateDebut = debut;
      _dateFin = fin;
    });
    unawaited(_sauvegarderFiltre(debut, fin));
  }

  @override
  void dispose() {
    _tabCtrl.dispose();
    super.dispose();
  }

  // ─────────────────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<PmuProvider>();

    // Prédictions filtrées selon la plage de dates choisie
    final allFiltered = provider.getPredictionsByDateRange(_dateDebut, _dateFin);
    final gainsNet = provider.getGainsNetByDateRange(_dateDebut, _dateFin);
    final miseTotal = allFiltered.fold(0.0, (s, p) => s + p.montantMise);
    final nbGagnes = allFiltered.where((p) => p.isCorrect == true).length;
    final nbPerdus = allFiltered.where((p) => p.isCorrect == false).length;
    final nbAttente = allFiltered.where((p) => p.isCorrect == null).length;
    final taux = allFiltered.isNotEmpty ? (nbGagnes / allFiltered.length) * 100 : 0.0;

    return Scaffold(
      backgroundColor: const Color(0xFF080E1A),
      appBar: AppBar(
        backgroundColor: const Color(0xFF0A1628),
        elevation: 0,
        title: const BandeauLisible(child: Row(children: [
          Icon(Icons.dashboard, color: Color(0xFFFFD700), size: 22),
          SizedBox(width: 8),
          Text('Mon Tableau de Bord',
              style: TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.bold,
                  fontSize: 17)),
        ])),
        actions: [
          // Indicateur de chargement du DataRefreshService
          Consumer<DataRefreshService>(
            builder: (ctx, svc, _) => svc.loading
                ? const Padding(
                    padding: EdgeInsets.symmetric(horizontal: 12),
                    child: SizedBox(
                      width: 20, height: 20,
                      child: CircularProgressIndicator(
                        color: Color(0xFF4CAF7D), strokeWidth: 2),
                    ),
                  )
                : IconButton(
                    icon: const Icon(Icons.refresh, color: Color(0xFF4CAF7D)),
                    tooltip: svc.lastRefreshLabel,
                    onPressed: () async {
                      await svc.refresh();
                      await provider.reloadPredictions();
                    },
                  ),
          ),
        ],
        bottom: TabBar(
          isScrollable: true,
          tabAlignment: TabAlignment.start,
          labelPadding: const EdgeInsets.symmetric(horizontal: 10),
          controller: _tabCtrl,
          indicatorColor: const Color(0xFFFFD700),
          labelColor: const Color(0xFFFFD700),
          unselectedLabelColor: Colors.white38,
          tabs: const [
            Tab(icon: Icon(Icons.bar_chart, size: 18), text: 'Stats'),
            Tab(icon: Icon(Icons.history, size: 18), text: 'Historique'),
            Tab(icon: Icon(Icons.show_chart, size: 18), text: 'Progression'),
            Tab(icon: Icon(Icons.settings, size: 18), text: 'Profil'),
          ],
        ),
      ),
      body: TabBarView(
        controller: _tabCtrl,
        children: [
          // ── Onglet Stats ──────────────────────────────────────────────────
          ProfileStatsTab(
            provider: provider,
            dateDebut: _dateDebut,
            dateFin: _dateFin,
            allFiltered: allFiltered,
            gainsNet: gainsNet,
            miseTotal: miseTotal,
            nbGagnes: nbGagnes,
            nbPerdus: nbPerdus,
            nbAttente: nbAttente,
            taux: taux,
            onPickDate: _pickDateRange,
            onResetDate: () => _appliquerFiltre(null, null), // ★ A14
          ),

          // ── Onglet Historique ─────────────────────────────────────────────
          ProfileHistoriqueTab(
            provider: provider,
            allFiltered: allFiltered,
            dateDebut: _dateDebut,
            dateFin: _dateFin,
            onPickDate: _pickDateRange,
            onResetDate: () => _appliquerFiltre(null, null), // ★ A14
          ),

          // ── Onglet Progression ★ Lot 3 ────────────────────────────────────
          // ★ BLOC 3 / LOT 3 — A09 : le même sous-ensemble filtré que les
          //   onglets Stats et Historique. Une période vide donne une liste
          //   vide — jamais tout l'historique.
          ProfileProgressionTab(
            provider: provider,
            predictionsFiltrees: allFiltered,
          ),

          // ── Onglet Profil / Paramètres ────────────────────────────────────
          ProfileProfilTab(provider: provider),
        ],
      ),
    );
  }

  // ─── Sélection de la plage de dates ─────────────────────────────────────────
  Future<void> _pickDateRange() async {
    final now = DateTime.now();
    final range = await showDateRangePicker(
      context: context,
      firstDate: DateTime(now.year - 2),
      lastDate: now,
      initialDateRange: _dateDebut != null && _dateFin != null
          ? DateTimeRange(start: _dateDebut!, end: _dateFin!)
          : null,
      builder: (ctx, child) => Theme(
        data: ThemeData.dark().copyWith(
          colorScheme: const ColorScheme.dark(
            primary: Color(0xFF4CAF7D),
            onPrimary: Colors.white,
            surface: Color(0xFF162033),
            onSurface: Colors.white,
          ),
          dialogTheme: const DialogThemeData(backgroundColor: Color(0xFF080E1A)),
        ),
        child: child!,
      ),
    );
    if (range != null) {
      _appliquerFiltre(range.start, range.end); // ★ A14
    }
  }
}

// ══════════════════════════════════════════════════════════════════════════════
//  Onglet STATS
// ══════════════════════════════════════════════════════════════════════════════

