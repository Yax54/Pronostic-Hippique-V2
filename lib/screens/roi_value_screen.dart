// ══════════════════════════════════════════════════════════════════════════════
//  roi_value_screen.dart — Écran ROI / Value Analytics
//  ★ v10.46 — Module 100% LECTURE SEULE
//  ★ v10.47 — Export PNG (RepaintBoundary + SharePlus)
//  ★ v10.48 — Export PNG complet (offscreen rendering — contenu intégral)
//
//  ⚠️ Aucune écriture dans IaMemoryService, poids ou SharedPreferences.
//      (★ PC-15 / BL2-A22 — EXCEPTION DOCUMENTÉE : les seules écritures sont
//      les 5 clés de PRÉFÉRENCE D'AFFICHAGE du filtre, exactement comme le
//      précédent `ia_stats_filtre_actif_v1` de la Précision IA. Elles ne
//      touchent NI l'apprentissage, NI les poids, NI les pronostics.)
//  Ce module est un radar ROI, pas un pilote automatique.
//
//  5 onglets :
//    0 Vue globale
//    1 Type de pari
//    2 Value
//    3 Outsiders
//    4 Faux favoris
// ══════════════════════════════════════════════════════════════════════════════

import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:flutter/rendering.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import '../models/roi_value_models.dart';
import '../services/finance_simulateur_officiel.dart';
import '../services/roi_value_service.dart';
// ★ PC-15 / BL2-A22 — normalisation des bornes de la période personnalisée.
import '../utils/date_utils.dart' show debutJour, finJour;
// ★ PC-19 — matrice `3 modes × 4 références` (consommateur 4/8).
import '../widgets/ia/panneau_matrice_autonome.dart';
import '../widgets/roi/roi_officiel_widgets.dart';
import '../widgets/roi/roi_tab_global.dart';
import '../widgets/roi/roi_tab_type_pari.dart';
import '../widgets/roi/roi_tab_value.dart';
import '../widgets/roi/roi_tab_outsiders.dart';
import '../widgets/roi/roi_tab_faux_favoris.dart';
import '../services/prefs_coherence.dart';

class RoiValueScreen extends StatefulWidget {
  const RoiValueScreen({super.key});

  @override
  State<RoiValueScreen> createState() => _RoiValueScreenState();
}

class _RoiValueScreenState extends State<RoiValueScreen>
    with SingleTickerProviderStateMixin {

  static const _bg   = Color(0xFF0A1628);
  static const _card = Color(0xFF132035);

  // Couleur en-tête export
  static const _exportBg = Color(0xFF0D1B2A);

  late TabController _tabController;
  RoiValueFilters _filters = const RoiValueFilters();

  static const _tabLabels = [
    'global', 'type_pari', 'value', 'outsiders', 'faux_favoris',
  ];
  static const _tabTitles = [
    '🌐 Vue globale',
    '🎯 Type de pari',
    '💎 Value',
    '🎰 Outsiders',
    '⚠️ Faux favoris',
  ];

  static const _disciplines = ['Toutes', 'Plat', 'Trot', 'Obstacle'];

  // ★ PC-15 / BL2-A22 — périodes alignées sur le mécanisme commun.
  //   Libellés affichés ≠ clés techniques ; la clé 'aujourdhui' n'existait
  //   pas, '7j'/'30j' étaient des fenêtres glissantes à l'heure près et
  //   'perso' est nouvelle. 'complet' reste la valeur par défaut.
  static const _periodes       = ['aujourdhui', '7j', '30j', 'perso', 'complet'];
  static const Map<String, String> _periodesLibelles = {
    'aujourdhui': 'Aujourd\'hui',
    '7j':         '7 jours',
    '30j':        '30 jours',
    'perso':      'Personnalisé',
    'complet':    'Complet',
  };
  static const _typesPari   = ['Tous', ...kTypesPariRoi];

  // ★ PC-15 / BL2-A22 — PRÉFÉRENCES D'AFFICHAGE DU FILTRE (5 clés).
  //   Précédent identique dans la Précision IA : `ia_stats_filtre_actif_v1`,
  //   `ia_stats_date_debut_v1`, `ia_stats_date_fin_v1` (backup_service l. 607).
  //   Écriture STRICTEMENT limitée à ces clés : aucun apprentissage, aucun
  //   poids, aucun pronostic n'est touché.
  static const _kFiltreDiscipline = 'roi_filtre_discipline_v1';
  static const _kFiltrePeriode    = 'roi_filtre_periode_v1';
  static const _kFiltreTypePari   = 'roi_filtre_type_pari_v1';
  static const _kFiltreDebutPerso = 'roi_filtre_debut_perso_v1';
  static const _kFiltreFinPerso   = 'roi_filtre_fin_perso_v1';

  bool _exporting = false;
  bool _recuperation = false;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 5, vsync: this);
    // ★ PC-15 / BL2-A22 — restauration des préférences d'affichage du filtre.
    //   Lecture seule, silencieuse, jamais bloquante. Valeurs invalides
    //   (période inconnue, date illisible) → repli sur la valeur par défaut,
    //   sans jamais inventer de borne.
    _restaurerFiltre();
    // ★ PC-10 : le ROI officiel lit le dépôt des résultats officiels.
    RoiValueService.instance.chargerDepotOfficiel().then((_) {
      if (mounted) setState(() {});
    });
  }

  /// ★ PC-15 / BL2-A22 — restaure le filtre depuis les 5 clés de préférence.
  Future<void> _restaurerFiltre() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final disc   = prefs.getString(_kFiltreDiscipline) ?? 'Toutes';
      final per    = prefs.getString(_kFiltrePeriode)    ?? 'complet';
      final tp     = prefs.getString(_kFiltreTypePari)   ?? 'Tous';
      final debutS = prefs.getString(_kFiltreDebutPerso);
      final finS   = prefs.getString(_kFiltreFinPerso);
      final debut  = debutS == null ? null : DateTime.tryParse(debutS);
      final fin    = finS   == null ? null : DateTime.tryParse(finS);
      if (!mounted) return;
      setState(() {
        _filters = RoiValueFilters(
          discipline: _disciplines.contains(disc) ? disc : 'Toutes',
          // Une période inconnue (ancienne valeur, clé corrompue) retombe sur
          // 'complet' : on n'applique pas un filtre qu'on ne sait pas lire.
          periode:    _periodes.contains(per) ? per : 'complet',
          typePari:   _typesPari.contains(tp) ? tp : 'Tous',
          debutPerso: debut == null ? null : debutJour(debut),
          finPerso:   fin == null ? null : finJour(fin),
        );
      });
    } catch (_) {
      // Silencieux — un filtre par défaut n'empêche jamais l'affichage.
    }
  }

  /// ★ PC-15 / BL2-A22 — persiste les 5 clés de préférence (affichage seul).
  Future<void> _persisterFiltre(RoiValueFilters f) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await PrefsCoherence.instance.ecrire(() => prefs.setString(_kFiltreDiscipline, f.discipline));
      await PrefsCoherence.instance.ecrire(() => prefs.setString(_kFiltrePeriode,    f.periode));
      await PrefsCoherence.instance.ecrire(() => prefs.setString(_kFiltreTypePari,   f.typePari));
      if (f.debutPerso != null) {
        await PrefsCoherence.instance.ecrire(() => prefs.setString(
            _kFiltreDebutPerso, f.debutPerso!.toIso8601String()));
      } else {
        await PrefsCoherence.instance.ecrire(() => prefs.remove(_kFiltreDebutPerso));
      }
      if (f.finPerso != null) {
        await PrefsCoherence.instance.ecrire(() => prefs.setString(_kFiltreFinPerso, f.finPerso!.toIso8601String()));
      } else {
        await PrefsCoherence.instance.ecrire(() => prefs.remove(_kFiltreFinPerso));
      }
    } catch (_) {
      // Silencieux — la préférence d'affichage n'est pas un mécanisme critique.
    }
  }

  /// ★ PC-10 — récupération, À LA DEMANDE, des rapports officiels manquants.
  Future<void> _recupererOfficiels() async {
    if (_recuperation) return;
    setState(() => _recuperation = true);
    CompletementOfficiel? r;
    try {
      r = await RoiValueService.instance.completerRapportsOfficiels(_filters);
    } catch (_) {
      r = null;
    }
    if (!mounted) return;
    setState(() => _recuperation = false);
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(r == null
          ? 'Récupération des rapports officiels impossible.'
          : '${r.obtenues} résultat(s) officiel(s) obtenu(s) sur '
              '${r.tentees} course(s) interrogée(s)'
              '${r.restantes > 0 ? ' — ${r.restantes} restante(s)' : ''}.'),
    ));
  }

  Widget _buildBarreOfficielle() {
    final n = RoiValueService.instance
        .coursesSansRapportOfficiel(_filters)
        .length;
    if (n == 0) return const SizedBox.shrink();
    return Container(
      color: _card,
      padding: const EdgeInsets.fromLTRB(12, 0, 4, 4),
      child: Row(children: [
        Expanded(
          child: Text(
            '$n course(s) sans rapport officiel conservé',
            style: const TextStyle(color: Colors.white54, fontSize: 13),
          ),
        ),
        TextButton(
          onPressed: _recuperation ? null : _recupererOfficiels,
          child: Text(_recuperation ? 'Récupération…' : 'Récupérer'),
        ),
      ]),
    );
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  // ─── Construit le widget de contenu pour l'onglet donné ───────────────────
  Widget _buildTabContent(int idx) {
    switch (idx) {
      case 0: return RoiTabGlobal(filters: _filters);
      case 1: return RoiTabTypePari(filters: _filters);
      case 2: return RoiTabValue(filters: _filters);
      case 3: return RoiTabOutsiders(filters: _filters);
      case 4: return RoiTabFauxFavoris(filters: _filters);
      default: return const SizedBox.shrink();
    }
  }

  // ─── Export PNG complet — offscreen rendering ★ v10.48 ───────────────────
  //
  //  Technique :
  //  1. Construire le contenu complet dans un widget offscreen
  //     (largeur = largeur écran, hauteur libre → IntrinsicHeight)
  //  2. Le monter via Overlay pour forcer le layout Flutter
  //  3. Attendre le rendu (2 frames)
  //  4. Capturer via RenderRepaintBoundary.toImage()
  //  5. Démonter l'overlay → partager via SharePlus
  //
  Future<void> _exporter() async {
    if (_exporting) return;
    setState(() => _exporting = true);

    OverlayEntry? overlayEntry;

    try {
      final tabIdx   = _tabController.index;
      final label    = _tabLabels[tabIdx];
      final title    = _tabTitles[tabIdx];
      final now      = DateTime.now();
      final dateStr  = '${now.day.toString().padLeft(2, "0")}/'
          '${now.month.toString().padLeft(2, "0")}/${now.year}  '
          '${now.hour.toString().padLeft(2, "0")}:'
          '${now.minute.toString().padLeft(2, "0")}';
      final filtreStr = [
        '📅 ${_filters.periode}',
        if (_filters.discipline != 'Toutes') '🏇 ${_filters.discipline}',
        if (_filters.typePari   != 'Tous')   '🎯 ${_filters.typePari}',
      ].join('  •  ');

      // Largeur de capture = largeur de l'écran courant
      final screenW = MediaQuery.of(context).size.width;
      final repaintKey = GlobalKey();

      // ── Widget offscreen complet ─────────────────────────────────────────
      // Positionné hors écran (left: -screenW * 2) → invisible mais rendu
      overlayEntry = OverlayEntry(
        builder: (_) => Positioned(
          left:  -screenW * 2,   // hors écran
          top:   0,
          width: screenW,
          child: RepaintBoundary(
            key: repaintKey,
            child: Material(
              color: _bg,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // ── En-tête export ──────────────────────────────────────
                  Container(
                    width: double.infinity,
                    color: _exportBg,
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 10),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(
                              '📈 ROI / Value — $title',
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 15,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                            Text(
                              dateStr,
                              style: const TextStyle(
                                  color: Colors.white54, fontSize: 13),
                            ),
                          ],
                        ),
                        if (filtreStr.isNotEmpty) ...[
                          const SizedBox(height: 4),
                          Text(
                            filtreStr,
                            style: const TextStyle(
                                color: Colors.white54, fontSize: 13),
                          ),
                        ],
                        const SizedBox(height: 4),
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 8, vertical: 3),
                          decoration: BoxDecoration(
                            color: Colors.teal.withValues(alpha: 0.15),
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: const Text(
                            '🔒 Lecture seule — Pronostic Hippique',
                            style: TextStyle(
                                color: Colors.teal, fontSize: 12),
                          ),
                        ),
                      ],
                    ),
                  ),
                  // ── Contenu onglet complet (non scrollable) ─────────────
                  // On extrait le contenu réel en remplaçant ListView par Column
                  _OffscreenTabContent(
                    tabIndex: tabIdx,
                    filters: _filters,
                    backgroundColor: _bg,
                    cardColor:       _card,
                  ),
                ],
              ),
            ),
          ),
        ),
      );

      // Monter l'overlay
      if (!mounted) return;
      Overlay.of(context).insert(overlayEntry);

      // Attendre 2 frames : layout + paint
      await Future.delayed(const Duration(milliseconds: 100));
      // ignore: use_build_context_synchronously
      await null; // microtask flush
      await Future.delayed(const Duration(milliseconds: 150));

      // Capturer
      final boundary = repaintKey.currentContext?.findRenderObject()
          as RenderRepaintBoundary?;

      if (boundary == null) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Erreur : rendu non disponible.')));
        }
        return;
      }

      final image    = await boundary.toImage(pixelRatio: 2.5);
      final byteData = await image.toByteData(format: ui.ImageByteFormat.png);
      if (byteData == null) return;

      final bytes = byteData.buffer.asUint8List();
      final dir   = await getTemporaryDirectory();
      final fname = 'roi_value_${label}_'
          '${now.year}${now.month.toString().padLeft(2, "0")}${now.day.toString().padLeft(2, "0")}'
          '_${now.hour.toString().padLeft(2, "0")}${now.minute.toString().padLeft(2, "0")}.png';
      final file  = File('${dir.path}/$fname');
      await file.writeAsBytes(bytes);

      await SharePlus.instance.share(ShareParams(
        files:   [XFile(file.path, mimeType: 'image/png')],
        subject: 'ROI/Value $title — ${_filters.periode} — Pronostic Hippique',
      ));

    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Erreur export : $e')));
      }
    } finally {
      overlayEntry?.remove();
      if (mounted) setState(() => _exporting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final nbTotal = RoiValueService.instance.nbPronosticsTotal;

    return Scaffold(
      backgroundColor: _bg,
      appBar: AppBar(
        backgroundColor: const Color(0xFF0D1B2A),
        elevation: 0,
        title: const Text(
          '📈 ROI / Value',
          style: TextStyle(color: Colors.white, fontSize: 20,
              fontWeight: FontWeight.bold),
        ),
        actions: [
          // ── Bouton Export PNG ──────────────────────────────────────────────
          Tooltip(
            message: 'Exporter contenu complet en PNG',
            child: IconButton(
              onPressed: _exporting ? null : _exporter,
              icon: _exporting
                  ? const SizedBox(
                      width: 20, height: 20,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.white70,
                      ),
                    )
                  : const Icon(Icons.ios_share, color: Colors.white, size: 22),
            ),
          ),
          // Nb pronostics source
          Container(
            margin: const EdgeInsets.only(right: 12),
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
            decoration: BoxDecoration(
              color: Colors.white10,
              borderRadius: BorderRadius.circular(8),
            ),
            child: Text(
              '$nbTotal courses',
              style: const TextStyle(color: Colors.white70, fontSize: 14),
            ),
          ),
        ],
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(100),
          child: Column(
            children: [
              // ── Bandeau lecture seule ──────────────────────────────────────
              Container(
                width: double.infinity,
                color: Colors.teal.withValues(alpha: 0.12),
                padding: const EdgeInsets.symmetric(vertical: 5, horizontal: 16),
                child: const Row(children: [
                  Icon(Icons.lock_outline, color: Colors.teal, size: 14),
                  SizedBox(width: 6),
                  Text(
                    'Lecture seule — aucune modification IA',
                    style: TextStyle(color: Colors.teal, fontSize: 14),
                  ),
                ]),
              ),
              // ── TabBar ─────────────────────────────────────────────────────
              TabBar(
                controller: _tabController,
                isScrollable: true,
                tabAlignment: TabAlignment.start,
                indicatorColor: Colors.amber,
                labelColor: Colors.white,
                unselectedLabelColor: Colors.white38,
                labelStyle: const TextStyle(fontSize: 14,
                    fontWeight: FontWeight.bold),
                unselectedLabelStyle: const TextStyle(fontSize: 14),
                tabs: const [
                  Tab(text: '🌐 Global'),
                  Tab(text: '🎯 Type pari'),
                  Tab(text: '💎 Value'),
                  Tab(text: '🎰 Outsiders'),
                  Tab(text: '⚠️ Faux favoris'),
                ],
              ),
            ],
          ),
        ),
      ),
      body: Column(
        children: [
          _buildFiltres(),
          // ★ PC-15 / BL2-A22 (2ᵉ passe) — sélection de période INCOMPLÈTE :
          //   on l'annonce au lieu d'afficher des chiffres portant sur tout
          //   l'historique sous l'étiquette « Personnalisé ».
          if (_filters.periode == 'perso' && !_filters.persoComplete)
            Container(
              width: double.infinity,
              color: const Color(0xFF5A3A00),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              child: const Text(
                'Sélection de période incomplète : aucune donnée n\'est comptée. '
                'Choisissez une date de début et une date de fin.',
                style: TextStyle(color: Color(0xFFFFD54F), fontSize: 12.5),
              ),
            ),
          _buildBarreOfficielle(),
          Expanded(
            child: TabBarView(
              controller: _tabController,
              children: [
                _buildTabContent(0),
                _buildTabContent(1),
                _buildTabContent(2),
                _buildTabContent(3),
                _buildTabContent(4),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // ─── Barre de filtres ──────────────────────────────────────────────────────

  /// ★ PC-15 / BL2-A22 — sélecteur de période personnalisée INCLUSIVE.
  ///   Les bornes sont normalisées au jour (debutJour / finJour) avant d'être
  ///   stockées : une borne à 15 h 30 ne doit pas exclure les pronostics du
  ///   matin du même jour. Si l'utilisateur annule, le filtre reste inchangé.
  Future<void> _choisirPeriodePerso() async {
    final now = DateTime.now();
    final range = await showDateRangePicker(
      context: context,
      firstDate: DateTime(now.year - 5),
      lastDate: finJour(now),
      initialDateRange: (_filters.debutPerso != null && _filters.finPerso != null)
          ? DateTimeRange(
              start: debutJour(_filters.debutPerso!),
              end:   debutJour(_filters.finPerso!),
            )
          : null,
    );
    if (range == null) return;
    if (!mounted) return;
    setState(() {
      _filters = _filters.copyWith(
        periode:    'perso',
        debutPerso: debutJour(range.start),
        finPerso:   finJour(range.end),
      );
    });
    _persisterFiltre(_filters);
  }

  Widget _buildFiltres() {
    return Container(
      color: _card,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      child: Row(children: [
        Expanded(child: _dropdownFiltre(
          value: _filters.periode,
          items: _periodes,
          label: '📅',
          libelles: _periodesLibelles,
          onChanged: (v) {
            if (v == 'perso') {
              _choisirPeriodePerso();
            } else if (v != null) {
              setState(() {
                _filters = _filters.copyWith(periode: v);
              });
              _persisterFiltre(_filters);
            }
          },
        )),
        const SizedBox(width: 8),
        Expanded(child: _dropdownFiltre(
          value: _filters.discipline,
          items: _disciplines,
          label: '🏇',
          onChanged: (v) => setState(() {
            _filters = _filters.copyWith(discipline: v);
            _persisterFiltre(_filters);
          }),
        )),
        const SizedBox(width: 8),
        Expanded(flex: 2, child: _dropdownFiltre(
          value: _filters.typePari,
          items: _typesPari,
          label: '🎯',
          onChanged: (v) => setState(() {
            _filters = _filters.copyWith(typePari: v);
            _persisterFiltre(_filters);
          }),
        )),
      ]),
    );
  }

  Widget _dropdownFiltre({
    required String value,
    required List<String> items,
    required String label,
    required void Function(String?) onChanged,
    Map<String, String>? libelles,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.06),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: Colors.white12),
      ),
      child: DropdownButtonHideUnderline(
        child: DropdownButton<String>(
          value: value,
          isExpanded: true,
          dropdownColor: const Color(0xFF1A2840),
          style: const TextStyle(color: Colors.white, fontSize: 14),
          icon: const Icon(Icons.keyboard_arrow_down,
              color: Colors.white38, size: 18),
          items: items.map((it) => DropdownMenuItem(
            value: it,
            child: Text(libelles?[it] ?? it,
                style: const TextStyle(fontSize: 14),
                overflow: TextOverflow.ellipsis),
          )).toList(),
          onChanged: onChanged,
        ),
      ),
    );
  }
}

// ══════════════════════════════════════════════════════════════════════════════
//  _OffscreenTabContent — rendu complet non-scrollable pour export PNG
//  ★ v10.48 — chaque onglet expose son contenu via _buildItems()
//
//  Principe : les widgets ROI retournent un ListView(children:[...]).
//  Pour l'export on récupère les mêmes items dans un Column
//  (pas de scroll → contenu intégral capturé).
// ══════════════════════════════════════════════════════════════════════════════

class _OffscreenTabContent extends StatelessWidget {
  final int tabIndex;
  final RoiValueFilters filters;
  final Color backgroundColor;
  final Color cardColor;

  const _OffscreenTabContent({
    required this.tabIndex,
    required this.filters,
    required this.backgroundColor,
    required this.cardColor,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      color: backgroundColor,
      padding: const EdgeInsets.all(16),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: _buildItems(),
      ),
    );
  }

  List<Widget> _buildItems() {
    switch (tabIndex) {
      case 0: return _itemsGlobal();
      case 1: return _itemsTypePari();
      case 2: return _itemsValue();
      case 3: return _itemsOutsiders();
      case 4: return _itemsFauxFavoris();
      default: return [];
    }
  }

  // ─── Onglet 0 : Vue globale ───────────────────────────────────────────────
  List<Widget> _itemsGlobal() {
    // ★ PC-19 — la rentabilité globale est lue À CÔTÉ de la matrice 3 × 4.
    //   ⚠️ La matrice n'entre dans AUCUN calcul de ROI : elle fournit le
    //      cadre comparatif, jamais un montant.
    return <Widget>[
      const PanneauMatriceAutonome(),
      ..._itemsGlobalCorps(),
    ];
  }

  List<Widget> _itemsGlobalCorps() {
    final summary = RoiValueService.instance.calculerResume(filters);
    final parDisc = RoiValueService.instance.roiParDiscipline(filters);
    final officiel = RoiValueService.instance.bilanOfficiel(filters);
    final officielParDisc = <String, BilanFinancierSimule>{
      for (final o in
          RoiValueService.instance.bilanOfficielParDiscipline(filters))
        o.label: o.bilan,
    };

    if (summary.nbCourses == 0) {
      return [_vide('Aucun pronostic avec résultat\npour les filtres sélectionnés.')];
    }

    return [
      CarteRoiOfficiel(bilan: officiel, cardColor: cardColor),
      const SizedBox(height: 16),
      _carteRoiGlobal(summary),
      const SizedBox(height: 16),
      _sectionTitle('📊 ROI par discipline'),
      const SizedBox(height: 8),
      ...parDisc.map((g) => _ligneDisc(g, officielParDisc[g.label])),
      const SizedBox(height: 24),
      _noteBasPage('💡 $kMentionRoiOfficiel\n\n$kMentionRoiEstime'),
    ];
  }

  Widget _carteRoiGlobal(RoiSummary s) {
    const gold     = Color(0xFFFFD700);
    final roiColor  = !s.roiChiffrable ? Colors.white38 : s.roi  >= 0 ? Colors.greenAccent : Colors.redAccent;
    final gainColor = !s.roiChiffrable ? Colors.white38 : s.gainNet >= 0 ? Colors.greenAccent : Colors.redAccent;
    return Container(
      margin: const EdgeInsets.only(bottom: 4),
      decoration: BoxDecoration(
        color: cardColor,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: (!s.roiChiffrable ? Colors.white38 : s.roi >= 0 ? Colors.greenAccent : Colors.redAccent)
              .withValues(alpha: 0.35),
        ),
      ),
      padding: const EdgeInsets.all(18),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
          const Expanded(
            child: Text('ROI Simple Gagnant (dividende conservé)',
                style: TextStyle(color: Colors.white70, fontSize: 16)),
          ),
          const SizedBox(width: 8),
          Text(
            libelleRoiEstime(s),
            style: TextStyle(color: roiColor, fontSize: 26,
                fontWeight: FontWeight.bold),
          ),
        ]),
        const Divider(color: Colors.white12, height: 20),
        _grille2col([
          _stat('Paris évalués', '${s.nbParisRoi}',          Colors.white),
          _stat('Paris chiffrés', '${s.nbParisChiffrables}', Colors.white),
          _stat('Gain net (S. Gagnant)',
              libelleGainNetEstime(s),
              gainColor),
          _stat('Mises chiffrées',
              '${s.misesChiffrables.toStringAsFixed(2)} €', Colors.white70),
          _stat('Gagnants',      '${s.gagnants}',            Colors.greenAccent),
          _stat('Perdants',      '${s.perdants}',            Colors.redAccent),
          _stat('Taux réussite', '${s.tauxReussite.toStringAsFixed(1)}%', Colors.white70),
          _stat('Cote moy. G',
              s.coteMoyenneGagnants > 0
                  ? s.coteMoyenneGagnants.toStringAsFixed(2) : '—',
              gold),
        ]),
        if (s.outsidersGagnants > 0) ...[
          const SizedBox(height: 10),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            decoration: BoxDecoration(
              color: Colors.amber.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: Colors.amber.withValues(alpha: 0.3)),
            ),
            child: Row(children: [
              const Text('🎰', style: TextStyle(fontSize: 16)),
              const SizedBox(width: 8),
              Text(
                '${s.outsidersGagnants} outsider(s) gagnant(s) — cote ≥ 8.0',
                style: const TextStyle(color: Colors.amber, fontSize: 14),
              ),
            ]),
          ),
        ],
      ]),
    );
  }

  Widget _ligneDisc(RoiByGroup g, BilanFinancierSimule? b) {
    final s       = g.summary;
    final roiColor = !s.roiChiffrable ? Colors.white38 : s.roi >= 0 ? Colors.greenAccent : Colors.redAccent;
    final emoji   = g.label == 'Plat' ? '🏇'
                  : g.label == 'Trot' ? '🐎' : '🏔️';
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: cardColor,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.white10),
      ),
      child: Row(children: [
        Text(emoji, style: const TextStyle(fontSize: 18)),
        const SizedBox(width: 10),
        Expanded(
          child: Text(g.label,
              style: const TextStyle(color: Colors.white, fontSize: 16,
                  fontWeight: FontWeight.w600)),
        ),
        if (s.nbParisRoi == 0)
          const Text('Pas de données',
              style: TextStyle(color: Colors.white38, fontSize: 14))
        else
          Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
            Text('${s.nbParisRoi} paris',
                style: const TextStyle(color: Colors.white54, fontSize: 14)),
            if (b != null)
              Text(
                libelleRoiOfficiel(b),
                style: TextStyle(color: couleurRoiOfficiel(b), fontSize: 18,
                    fontWeight: FontWeight.bold),
              ),
            if (b != null)
              Text('officiel · ${libelleEffectifOfficiel(b)}',
                  style: const TextStyle(color: Colors.white38, fontSize: 12)),
            if (s.roiChiffrable)
              Text('S. Gagnant ${libelleRoiEstime(s)}',
                  style: TextStyle(color: roiColor, fontSize: 13)),
          ]),
      ]),
    );
  }

  // ─── Onglet 1 : Type de pari ──────────────────────────────────────────────
  List<Widget> _itemsTypePari() {
    final groupes = RoiValueService.instance.roiParTypePari(filters);
    final avecDonnees = groupes.where((g) => g.summary.nbParisRoi > 0).toList();
    final officiels = <String, RoiOfficielParGroupe>{
      for (final o
          in RoiValueService.instance.bilanOfficielParTypePari(filters))
        o.label: o,
    };
    if (avecDonnees.isEmpty) {
      return [_vide('Aucune donnée disponible.\nEnregistrez des résultats pour voir le ROI par type.')];
    }
    return [
      _headerTypePari(),
      const SizedBox(height: 8),
      ...groupes.map((g) => _ligneType(g, officiels[g.label]!)),
      const SizedBox(height: 16),
      _noteBasPage('💡 Colonne ROI : aux rapports officiels.\n\n'
          '$kMentionRoiOfficiel\n\n$kMentionRoiEstime'),
    ];
  }

  Widget _headerTypePari() => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
    child: Row(children: const [
      Expanded(flex: 3, child: Text('Type',     style: TextStyle(color: Colors.white54, fontSize: 14, fontWeight: FontWeight.bold))),
      Expanded(flex: 1, child: Text('Nb',       style: TextStyle(color: Colors.white54, fontSize: 14), textAlign: TextAlign.center)),
      Expanded(flex: 2, child: Text('Réussite', style: TextStyle(color: Colors.white54, fontSize: 14), textAlign: TextAlign.center)),
      Expanded(flex: 2, child: Text('ROI',      style: TextStyle(color: Colors.white54, fontSize: 14), textAlign: TextAlign.right)),
    ]),
  );

  Widget _ligneType(RoiByGroup g, RoiOfficielParGroupe groupe) {
    final b        = groupe.bilan;
    final s        = g.summary;
    final roiColor = s.nbParisRoi == 0 ? Colors.white24
        : couleurRoiOfficiel(b);
    return Container(
      margin: const EdgeInsets.only(bottom: 6),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: cardColor,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.white10),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Expanded(flex: 3,
            child: Text(g.label,
                style: const TextStyle(color: Colors.white, fontSize: 16,
                    fontWeight: FontWeight.w600)),
          ),
          Expanded(flex: 1,
            child: Text(s.nbParisRoi == 0 ? '—' : '${s.nbParisRoi}',
                style: const TextStyle(color: Colors.white70, fontSize: 16),
                textAlign: TextAlign.center),
          ),
          Expanded(flex: 2,
            child: Text(s.nbParisRoi == 0 ? '—'
                : '${s.tauxReussite.toStringAsFixed(0)}%',
                style: const TextStyle(color: Colors.white70, fontSize: 16),
                textAlign: TextAlign.center),
          ),
          Expanded(flex: 2,
            child: Text(
              s.nbParisRoi == 0 ? 'N/A'
                  : libelleRoiOfficiel(b),
              style: TextStyle(color: roiColor, fontSize: 16,
                  fontWeight: FontWeight.bold),
              textAlign: TextAlign.right,
            ),
          ),
        ]),
        if (s.nbParisRoi > 0) ...[
          const SizedBox(height: 6),
          Wrap(spacing: 16, runSpacing: 4, children: [
            Text(
              'Officiel : net ${libelleNetOfficiel(b)} · '
              '${libelleEffectifOfficiel(b)}',
              style: TextStyle(color: couleurRoiOfficiel(b), fontSize: 14),
            ),
            if (s.roiChiffrable)
              Text(
                'Dividende conservé : ROI ${libelleRoiEstime(s)} · '
                'net ${libelleGainNetEstime(s)}',
                style: TextStyle(
                    color: s.gainNet >= 0
                        ? Colors.greenAccent
                        : Colors.redAccent,
                    fontSize: 14),
              ),
            if (s.coteMoyenneGagnants > 0)
              Text('Cote moy. : ${s.coteMoyenneGagnants.toStringAsFixed(2)}',
                  style: const TextStyle(color: Colors.amber, fontSize: 14)),
          ]),
          // ★ É10 / E10-L3-19 — intervalle de confiance du ROI officiel.
          //   Même présentation commune que l'onglet : aucun calcul ici.
          LigneIntervalleRoiOfficiel(intervalle: groupe.intervalleRoi),
        ],
      ]),
    );
  }

  // ─── Onglet 2 : Value ─────────────────────────────────────────────────────
  List<Widget> _itemsValue() {
    final values = RoiValueService.instance.detecterValue(filters);
    if (values.isEmpty) {
      return [_vide('🔍 Aucune divergence détectée\n\n'
          'Critères : score IA ≥ 70 + cote ≥ 5.0 + divergence ≥ 60')];
    }
    final gagnees = values.where((v) => v.gagne).length;
    final tx      = gagnees / values.length * 100;
    return [
      _bandeauResume3(values.length, gagnees, tx),
      const SizedBox(height: 12),
      ...values.map((v) => _carteValue(v)),
      const SizedBox(height: 16),
      _noteBasPage('★ Mesure de DIVERGENCE, et non de valeur : ce score corrèle 0,683 '
          'avec −ln(cote). Le ROI mesuré des divergences ≥ 60 est de −9,5 % '
          '[−15,8 ; −2,6] : aucune sélection gagnante. Ces lignes décrivent un écart '
          'entre l\'IA et le marché, PAS un pari rentable.'),
    ];
  }

  Widget _bandeauResume3(int total, int gagnees, double tx) {
    const purple = Color(0xFF9C27B0);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: BoxDecoration(
        color: purple.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: purple.withValues(alpha: 0.3)),
      ),
      child: Row(mainAxisAlignment: MainAxisAlignment.spaceAround, children: [
        _mini('Détectées', '$total',   Colors.white),
        _mini('Validées',  '$gagnees', Colors.greenAccent),
        _mini('Taux', '${tx.toStringAsFixed(0)}%',
            tx >= 30 ? Colors.greenAccent : Colors.orange),
      ]),
    );
  }

  Widget _carteValue(ValueOpportunity v) {
    const purple = Color(0xFF9C27B0);
    final couleur = v.gagne ? Colors.greenAccent : Colors.redAccent;
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: cardColor,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: (v.gagne ? Colors.greenAccent : Colors.white12)
              .withValues(alpha: 0.3),
        ),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Expanded(
            child: Text(v.date, style: const TextStyle(color: Colors.white54, fontSize: 14),
                overflow: TextOverflow.ellipsis),
          ),
          const SizedBox(width: 6),
          _chip(v.discipline, Colors.white24),
          const SizedBox(width: 6),
          Text(v.gagne ? '✅' : '❌', style: const TextStyle(fontSize: 16)),
        ]),
        const SizedBox(height: 6),
        Text(v.courseNom,
            style: const TextStyle(color: Colors.white, fontSize: 16,
                fontWeight: FontWeight.w600),
            maxLines: 2, overflow: TextOverflow.ellipsis),
        const SizedBox(height: 4),
        Wrap(
          spacing: 8, runSpacing: 4,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            _chip(v.typePari, purple.withValues(alpha: 0.4)),
            Text('N°${v.favoriIa}',
                style: const TextStyle(color: Colors.white70, fontSize: 14)),
          ],
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 12, runSpacing: 8,
          children: [
            _kv('Score IA', v.scoreIa.toStringAsFixed(0),   Colors.amber),
            _kv('Cote',     v.cote.toStringAsFixed(1),           Colors.white70),
            _kv('Diverg.',  v.divergence.toStringAsFixed(0), purple),
            if (v.gagne)
              _kv('Retour (S. Gagnant)', v.retour == null ? 'non chiffrable' : '+${v.retour!.toStringAsFixed(2)} €', couleur),
          ],
        ),
        const SizedBox(height: 6),
        Text(v.explication,
            style: TextStyle(color: couleur.withValues(alpha: 0.8), fontSize: 14),
            maxLines: 3, overflow: TextOverflow.ellipsis),
      ]),
    );
  }

  // ─── Onglet 3 : Outsiders ─────────────────────────────────────────────────
  List<Widget> _itemsOutsiders() {
    // ★ PC-19 — matrice 3 × 4 à côté de l'analyse des outsiders (6/8).
    //   ⚠️ Aucune sélection d'outsider n'est modifiée : la matrice informe
    //      le lecteur, elle ne choisit aucun cheval.
    return <Widget>[
      const PanneauMatriceAutonome(),
      ..._itemsOutsidersCorps(),
    ];
  }

  List<Widget> _itemsOutsidersCorps() {
    final outsiders = RoiValueService.instance.analyserOutsiders(filters);
    if (outsiders.isEmpty) {
      return [_vide('🎰 Aucun outsider rentable détecté\n\n'
          'Critères : cote ≥ 8.0 + arrivé dans le top 3 réel')];
    }
    final detectes = outsiders.where((o) => o.detecteParIa).length;
    final ratesPct = (outsiders.length - detectes) / outsiders.length * 100;
    return [
      _bandeauOutsiders(outsiders.length, detectes, ratesPct),
      const SizedBox(height: 12),
      ...outsiders.map((o) => _carteOutsider(o)),
      const SizedBox(height: 16),
      _noteBasPage('💡 Outsider = cheval avec cote ≥ 8.0 arrivé dans le top 3 réel.\n'
          'Détecté = présent dans le top 5 IA au moment du pronostic.'),
    ];
  }

  Widget _bandeauOutsiders(int total, int detectes, double ratesPct) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: BoxDecoration(
        color: Colors.amber.withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.amber.withValues(alpha: 0.3)),
      ),
      child: Row(mainAxisAlignment: MainAxisAlignment.spaceAround, children: [
        _mini('Total',       '$total',    Colors.white),
        _mini('Détectés IA', '$detectes', Colors.greenAccent),
        _mini('Ratés', '${ratesPct.toStringAsFixed(0)}%',
            ratesPct > 50 ? Colors.redAccent : Colors.orange),
      ]),
    );
  }

  Widget _carteOutsider(OutsiderAnalyse o) {
    final couleur   = o.detecteParIa ? Colors.greenAccent : Colors.redAccent;
    final rangIaStr = o.rangIa == 0   ? 'Non classé' : 'Rang IA : ${o.rangIa}';
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: cardColor,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.white10),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Expanded(
            child: Text(o.date, style: const TextStyle(color: Colors.white54, fontSize: 14),
                overflow: TextOverflow.ellipsis),
          ),
          const SizedBox(width: 6),
          _chip(o.discipline, Colors.white12),
          const SizedBox(width: 6),
          Text(o.detecteParIa ? '✅ Vu' : '❌ Raté',
              style: TextStyle(color: couleur, fontSize: 14,
                  fontWeight: FontWeight.bold)),
        ]),
        const SizedBox(height: 6),
        Text(o.courseNom,
            style: const TextStyle(color: Colors.white, fontSize: 16,
                fontWeight: FontWeight.w600),
            maxLines: 2, overflow: TextOverflow.ellipsis),
        const SizedBox(height: 8),
        Wrap(
          spacing: 16, runSpacing: 8,
          children: [
            _kv('N°',        o.numero,                  Colors.amber),
            _kv('Cote',      o.cote.toStringAsFixed(1), Colors.amber),
            _kv('Rang réel', '${o.rangReel}ème',        Colors.white70),
            _kv('IA',        rangIaStr,                 couleur),
          ],
        ),
        const SizedBox(height: 6),
        Text(o.commentaire,
            style: TextStyle(color: couleur.withValues(alpha: 0.8), fontSize: 14),
            maxLines: 3, overflow: TextOverflow.ellipsis),
      ]),
    );
  }

  // ─── Onglet 4 : Faux favoris ──────────────────────────────────────────────
  List<Widget> _itemsFauxFavoris() {
    final fauxFav = RoiValueService.instance.detecterFauxFavoris(filters);
    if (fauxFav.isEmpty) {
      return [_vide('✅ Aucun faux favori détecté\n\n'
          'Critères : confiance IA ≥ 80 + pari perdant')];
    }
    final confMoy = fauxFav.map((f) => f.confianceIa).reduce((a, b) => a + b)
        / fauxFav.length;
    return [
      _bandeauFauxFav(fauxFav.length, confMoy),
      const SizedBox(height: 12),
      ...fauxFav.map((f) => _carteFauxFavori(f)),
      const SizedBox(height: 16),
      _noteBasPage('💡 Faux favori IA = confiance prédite ≥ 80% mais pari non validé.\n'
          'Permet d\'identifier les situations où l\'IA sur-estime ses chances.'),
    ];
  }

  Widget _bandeauFauxFav(int total, double confMoy) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: BoxDecoration(
        color: Colors.redAccent.withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.redAccent.withValues(alpha: 0.3)),
      ),
      child: Row(mainAxisAlignment: MainAxisAlignment.spaceAround, children: [
        _mini('Faux favoris', '$total',                      Colors.redAccent),
        _mini('Conf. moy.',   '${confMoy.toStringAsFixed(0)}%', Colors.orange),
      ]),
    );
  }

  Widget _carteFauxFavori(FauxFavoriIa f) {
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: cardColor,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.redAccent.withValues(alpha: 0.25)),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Expanded(
            child: Text(f.date, style: const TextStyle(color: Colors.white54, fontSize: 14),
                overflow: TextOverflow.ellipsis),
          ),
          const SizedBox(width: 6),
          _chip(f.discipline, Colors.white12),
          const SizedBox(width: 6),
          const Text('❌ Perdant',
              style: TextStyle(color: Colors.redAccent, fontSize: 14,
                  fontWeight: FontWeight.bold)),
        ]),
        const SizedBox(height: 6),
        Text(f.courseNom,
            style: const TextStyle(color: Colors.white, fontSize: 16,
                fontWeight: FontWeight.w600),
            maxLines: 2, overflow: TextOverflow.ellipsis),
        const SizedBox(height: 4),
        _chip(f.typePari, Colors.deepPurple.withValues(alpha: 0.4)),
        const SizedBox(height: 8),
        Wrap(
          spacing: 16, runSpacing: 8,
          children: [
            _kv('N°',       f.favoriIa, Colors.orange),
            _kv('Confiance', '${f.confianceIa.toStringAsFixed(0)}%',
                f.confianceIa >= 90 ? Colors.redAccent : Colors.orange),
            _kv('Cote', f.cote > 0 ? f.cote.toStringAsFixed(1) : '—',
                Colors.white70),
          ],
        ),
        const SizedBox(height: 6),
        Row(children: [
          const Icon(Icons.info_outline, color: Colors.white38, size: 14),
          const SizedBox(width: 6),
          Expanded(
            child: Text(f.raisonProbable,
                style: const TextStyle(color: Colors.white54, fontSize: 14)),
          ),
        ]),
      ]),
    );
  }

  // ─── Helpers communs ──────────────────────────────────────────────────────

  Widget _grille2col(List<Widget> items) {
    final rows = <Widget>[];
    for (var i = 0; i < items.length; i += 2) {
      rows.add(Row(children: [
        Expanded(child: items[i]),
        if (i + 1 < items.length) Expanded(child: items[i + 1]),
      ]));
      if (i + 2 < items.length) rows.add(const SizedBox(height: 10));
    }
    return Column(children: rows);
  }

  Widget _stat(String label, String value, Color valueColor) =>
    Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text(label, style: const TextStyle(color: Colors.white38, fontSize: 14)),
      const SizedBox(height: 2),
      Text(value, style: TextStyle(color: valueColor, fontSize: 18,
          fontWeight: FontWeight.bold)),
    ]);

  Widget _mini(String label, String value, Color color) =>
    Column(children: [
      Text(value, style: TextStyle(color: color, fontSize: 20,
          fontWeight: FontWeight.bold)),
      Text(label, style: const TextStyle(color: Colors.white54, fontSize: 14)),
    ]);

  Widget _chip(String label, Color bg) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
    decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(6)),
    child: Text(label, style: const TextStyle(color: Colors.white, fontSize: 12)),
  );

  Widget _kv(String label, String value, Color color) =>
    Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text(label, style: const TextStyle(color: Colors.white38, fontSize: 12)),
      Text(value, style: TextStyle(color: color, fontSize: 16,
          fontWeight: FontWeight.bold)),
    ]);

  Widget _sectionTitle(String t) => Text(t,
      style: const TextStyle(color: Colors.white, fontSize: 18,
          fontWeight: FontWeight.bold));

  Widget _noteBasPage(String msg) => Container(
    padding: const EdgeInsets.all(12),
    decoration: BoxDecoration(
      color: Colors.white.withValues(alpha: 0.04),
      borderRadius: BorderRadius.circular(10),
    ),
    child: Text(msg,
        style: const TextStyle(color: Colors.white38, fontSize: 14)),
  );

  Widget _vide(String msg) => Padding(
    padding: const EdgeInsets.all(32),
    child: Text(msg, textAlign: TextAlign.center,
        style: const TextStyle(color: Colors.white38, fontSize: 16)),
  );
}
