import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import '../../services/ia_memory_service.dart';
import '../../services/ia_memory_models.dart';
import '../../services/ia_audit_cache_service.dart';
// ★ PC-19 — matrice `3 modes × 4 références` (consommateur 3/8).
import 'panneau_matrice_autonome.dart';
// ★ PC-15 / BL2-A17 — règle diagnostique commune d'utilité d'un critère.
import 'ia_widgets_communs.dart';

// ─────────────────────────────────────────────────────────────────────────────
// Onglet Audit Critères IA — lecture seule
// Analyse les 19 critères A→S sur l'historique réel stocké
// Affiche : Top3 moy. / HorsTop5 moy. / Delta / Diagnostic
// ─────────────────────────────────────────────────────────────────────────────

class IaTabAudit extends StatefulWidget {
  const IaTabAudit({super.key});

  @override
  State<IaTabAudit> createState() => _IaTabAuditState();
}

class _IaTabAuditState extends State<IaTabAudit> {
  final GlobalKey _repaintKey = GlobalKey();
  List<_CritereAudit> _resultats = [];
  int _nbCourses = 0;
  int _nbPartants = 0;
  bool _calcule = false;

  final IaAuditCacheService _cache = IaAuditCacheService();

  // ── Labels des 19 critères A→S ────────────────────────────────────────────
  static const Map<String, String> _labels = {
    'f':  'A — Forme récente',
    'g':  'B — Gains carrière',
    'r':  'C — Record / Vitesse',
    'c':  'D — Cote marché',
    'k':  'E — Constance',
    'v':  'F — Victoires récentes',
    'd':  'G — Discipline',
    'ds': 'H — Distance spécifique',
    'j':  'I — Jockey / Driver',
    'rp': 'J — Repos / Fraîcheur',
    'hp': 'K — Hippodrome',
    'en': 'L — Entraîneur',
    'el': 'M — ELO dynamique',
    'tr': 'N — Terrain',
    'dv': 'O — Divergence forme/cote',
    'pr': 'P — Poids porté',
    'pg': 'Q — Progression carrière',
    'mc': 'R — Mouvement de cote',
    'pd': 'S — Place au départ',
  };

  @override
  void initState() {
    super.initState();
    _chargerOuCalculer();
  }

  // ── Cache : charger depuis le cache ou recalculer ★ v10.33 ───────────────
  Future<void> _chargerOuCalculer() async {
    final svc = IaMemoryService.instance;
    final nbAvecResultat = svc.pronostics
        .where((p) => p.resultatsReels && p.arriveeReelle != null && p.arriveeReelle!.isNotEmpty)
        .length;

    // Tentative lecture cache
    // ★ PC-15 / BL2-A18 — empreinte du CONTENU de la cohorte.
    final String empreinte =
        IaAuditCacheService.empreinteCohorte(svc.pronostics
            .where((p) =>
                p.resultatsReels &&
                p.arriveeReelle != null &&
                p.arriveeReelle!.isNotEmpty)
            .toList());
    final valide =
        await _cache.isCacheValid(nbAvecResultat, empreinteCohorte: empreinte);
    if (valide) {
      final cached = await _cache.readCache();
      final raw = cached?['auditUtiliteGlobal'];
      if (raw is Map<String, dynamic>) {
        final rawCriteres = raw['criteres'] as List?;
        if (rawCriteres != null && rawCriteres.isNotEmpty) {
          final resultats = rawCriteres
              .map((e) => _CritereAudit.fromJson(e as Map<String, dynamic>))
              .toList();
          if (mounted) {
            setState(() {
              _resultats  = resultats;
              _nbCourses  = (raw['nbCourses'] as int?) ?? 0;
              _nbPartants = (raw['nbPartants'] as int?) ?? 0;
              _calcule    = true;
            });
          }
          return;
        }
      }
    }

    // Recalcul + mise en cache
    _calculer();
  }

  // ── Calcul de l'audit sur l'historique ───────────────────────────────────
  Future<void> _calculer() async {
    final svc = IaMemoryService.instance;
    final pronostics = svc.pronostics
        .where((p) => p.resultatsReels && p.arriveeReelle != null && p.arriveeReelle!.isNotEmpty)
        .toList();

    if (pronostics.isEmpty) {
      if (mounted) setState(() { _calcule = true; });
      return;
    }

    // Accumulateurs par critère
    final Map<String, List<double>> top3Scores    = {};
    final Map<String, List<double>> horsTop5Scores = {};

    int nbPartantsTotal = 0;

    for (final prono in pronostics) {
      final arrivee = prono.arriveeReelle!;
      final top3Set = arrivee.take(3).toSet();
      final top5Set = arrivee.take(5).toSet();

      for (final entry in prono.scoresCriteres.entries) {
        final numero = entry.key;
        final sc     = entry.value;
        final numInt = int.tryParse(numero);
        if (numInt == null) continue;

        final isTop3    = top3Set.contains(numInt);
        final isHorsTop5 = !top5Set.contains(numInt);

        final critMap = sc.toMap();
        for (final crit in _labels.keys) {
          final val = critMap[crit];
          if (val == null) continue;
          if (isTop3) {
            top3Scores.putIfAbsent(crit, () => []).add(val);
          } else if (isHorsTop5) {
            horsTop5Scores.putIfAbsent(crit, () => []).add(val);
          }
        }
        nbPartantsTotal++;
      }
    }

    // Construction des résultats
    final resultats = <_CritereAudit>[];
    for (final crit in _labels.keys) {
      final t3  = top3Scores[crit]    ?? [];
      final ht5 = horsTop5Scores[crit] ?? [];
      if (t3.isEmpty && ht5.isEmpty) continue;

      final moyTop3    = t3.isEmpty  ? 0.0 : t3.reduce((a, b) => a + b) / t3.length;
      final moyHorsTop5 = ht5.isEmpty ? 0.0 : ht5.reduce((a, b) => a + b) / ht5.length;
      final delta = moyTop3 - moyHorsTop5;

      resultats.add(_CritereAudit(
        cle:         crit,
        label:       _labels[crit]!,
        moyTop3:     moyTop3,
        moyHorsTop5: moyHorsTop5,
        delta:       delta,
        nbTop3:      t3.length,
        nbHorsTop5:  ht5.length,
      ));
    }

    // Tri par delta décroissant
    resultats.sort((a, b) => b.delta.compareTo(a.delta));

    // Mise en cache ★ v10.33
    final cacheActuel = await _cache.readCache();
    await _cache.writeCache(
      nbPronosticsAvecResultat: pronostics.length,
      empreinteCohorte: IaAuditCacheService.empreinteCohorte(
        IaMemoryService.instance.pronostics
            .where((p) =>
                p.resultatsReels &&
                p.arriveeReelle != null &&
                p.arriveeReelle!.isNotEmpty)
            .toList(),
      ),
      auditUtiliteGlobal: {
        'criteres':    resultats.map((r) => r.toJson()).toList(),
        'nbPartants':  nbPartantsTotal,
        'nbCourses':   pronostics.length,
      },
      auditCriteresVivants: cacheActuel?['auditCriteresVivants'],
      auditCorrelations:    cacheActuel?['auditCorrelations'],
      auditParDiscipline:   cacheActuel?['auditParDiscipline'],
    );

    if (mounted) {
      setState(() {
        _resultats   = resultats;
        _nbCourses   = pronostics.length;
        _nbPartants  = nbPartantsTotal;
        _calcule     = true;
      });
    }
  }

  // ── Export — tableau complet via ScrollController ─────────────────────────
  Future<void> _exporterJpeg() async {
    try {
      // On capture le RepaintBoundary qui enveloppe la Column complète
      // La Column est dans un SingleChildScrollView — on doit d'abord
      // faire défiler jusqu'en haut, puis capturer toute la hauteur de scroll
      final boundary = _repaintKey.currentContext?.findRenderObject() as RenderRepaintBoundary?;
      if (boundary == null) return;

      // Forcer le rendu de toute la hauteur du scroll
      final image = await boundary.toImage(pixelRatio: 2.5);
      final byteData = await image.toByteData(format: ui.ImageByteFormat.png);
      if (byteData == null) return;

      final pngBytes = byteData.buffer.asUint8List();
      final tempDir  = await getTemporaryDirectory();
      final file     = File('${tempDir.path}/audit_ia_criteres.png');
      await file.writeAsBytes(pngBytes);

      await SharePlus.instance.share(
        ShareParams(
          files: [XFile(file.path, mimeType: 'image/png')],
          subject: 'Audit Critères IA — Pronostic Hippique',
        ),
      );
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Erreur export : $e')),
        );
      }
    }
  }



  // ── Build ─────────────────────────────────────────────────────────────────
  @override
  Widget build(BuildContext context) {
    if (!_calcule) {
      return const Center(child: CircularProgressIndicator(color: Color(0xFFFFD700)));
    }

    if (_resultats.isEmpty) {
      return const Center(
        child: Padding(
          padding: EdgeInsets.all(32),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Text('🔬', style: TextStyle(fontSize: 48)),
              SizedBox(height: 16),
              Text(
                'Pas encore de données suffisantes',
                style: TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.bold),
                textAlign: TextAlign.center,
              ),
              SizedBox(height: 8),
              Text(
                'L\'audit nécessite des courses avec résultats réels enregistrés.',
                style: TextStyle(color: Colors.white54, fontSize: 15),
                textAlign: TextAlign.center,
              ),
            ],
          ),
        ),
      );
    }

    return Column(
      children: [
        // ★ PC-19 — MATRICE 3 × 4, au-dessus du détail d'audit.
        //
        //   L'audit juge des pronostics ; la matrice lui donne la référence
        //   de comparaison qui manquait. Elle est placée en TÊTE pour être
        //   lue comme un CADRE, et non comme un résultat d'audit.
        const Padding(
          padding: EdgeInsets.fromLTRB(12, 12, 12, 0),
          child: PanneauMatriceAutonome(),
        ),
        // ── Bouton export ────────────────────────────────────────────────
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  '$_nbCourses courses • $_nbPartants partants analysés',
                  style: const TextStyle(color: Colors.white54, fontSize: 14),
                ),
              ),
              ElevatedButton.icon(
                onPressed: _exporterJpeg,
                icon: const Icon(Icons.share, size: 15),
                label: const Text('Export', style: TextStyle(fontSize: 15)),
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFFFFD700),
                  foregroundColor: Colors.black,
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                  elevation: 0,
                ),
              ),
            ],
          ),
        ),

        // ── Légende ──────────────────────────────────────────────────────
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
          child: Row(
            children: [
              _legendePuce(const Color(0xFF00E676), 'Très utile'),
              const SizedBox(width: 10),
              _legendePuce(const Color(0xFF2196F3), 'Utile'),
              const SizedBox(width: 10),
              _legendePuce(const Color(0xFFFF6D00), 'Léger'),
              const SizedBox(width: 10),
              _legendePuce(Colors.white38, 'Neutre'),
              const SizedBox(width: 10),
              _legendePuce(const Color(0xFFEF5350), 'Trompeur'),
            ],
          ),
        ),

        // ── Tableau scrollable avec capture complète ──────────────────────
        Expanded(
          child: SingleChildScrollView(
            child: RepaintBoundary(
              key: _repaintKey,
              child: ColoredBox(
                color: const Color(0xFF0D1B2A),
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      // En-tête tableau
                      _buildEnTete(),
                      const SizedBox(height: 6),
                      // Toutes les lignes (pas de ListView — Column complète)
                      ..._resultats.map((r) => _buildLigne(r)),
                      const SizedBox(height: 16),
                      // Note de bas de page
                      Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.04),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: const Text(
                          '🔍 Lecture seule — aucun poids modifié.\n'
                          'Top3 = chevaux arrivés 1er/2e/3e • HorsTop5 = arrivés 6e et au-delà.\n'
                          'Delta positif = le critère discrimine bien les bons chevaux.',
                          style: TextStyle(color: Colors.white38, fontSize: 14, height: 1.5),
                        ),
                      ),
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

  Widget _legendePuce(Color color, String label) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(width: 10, height: 10, decoration: BoxDecoration(color: color, shape: BoxShape.circle)),
        const SizedBox(width: 4),
        Text(label, style: const TextStyle(color: Colors.white54, fontSize: 14)),
      ],
    );
  }

  Widget _buildEnTete() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: const Color(0xFFFFD700).withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: const Color(0xFFFFD700).withValues(alpha: 0.2)),
      ),
      child: const Row(
        children: [
          Expanded(flex: 5, child: Text('Critère', style: TextStyle(color: Color(0xFFFFD700), fontSize: 15, fontWeight: FontWeight.bold))),
          SizedBox(width: 6),
          _ColHeader('Top3'),
          SizedBox(width: 6),
          _ColHeader('Hors5'),
          SizedBox(width: 6),
          _ColHeader('Delta'),
          SizedBox(width: 6),
          Expanded(flex: 3, child: Text('Diagnostic', style: TextStyle(color: Color(0xFFFFD700), fontSize: 15, fontWeight: FontWeight.bold), textAlign: TextAlign.center)),
        ],
      ),
    );
  }

  Widget _buildLigne(_CritereAudit r) {
    final color     = r.couleur;
    final diag      = r.diagnostic;

    return Container(
      margin: const EdgeInsets.only(bottom: 5),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.05),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: color.withValues(alpha: 0.18)),
      ),
      child: Row(
        children: [
          // Label critère
          Expanded(
            flex: 5,
            child: Text(
              r.label,
              style: TextStyle(color: color, fontSize: 15, fontWeight: FontWeight.w600),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
          const SizedBox(width: 6),
          // Top3
          _ValCell(r.moyTop3.toStringAsFixed(1), Colors.white70),
          const SizedBox(width: 6),
          // HorsTop5
          _ValCell(r.moyHorsTop5.toStringAsFixed(1), Colors.white54),
          const SizedBox(width: 6),
          // Delta
          _ValCell(
            '${r.delta >= 0 ? '+' : ''}${r.delta.toStringAsFixed(1)}',
            color,
            bold: true,
          ),
          const SizedBox(width: 6),
          // Diagnostic
          Expanded(
            flex: 3,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
              decoration: BoxDecoration(
                color: color.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(6),
              ),
              child: Text(
                diag,
                style: TextStyle(color: color, fontSize: 14, fontWeight: FontWeight.bold),
                textAlign: TextAlign.center,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ── Widgets helpers ───────────────────────────────────────────────────────────

class _ColHeader extends StatelessWidget {
  final String text;
  const _ColHeader(this.text);

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 42,
      child: Text(
        text,
        style: const TextStyle(color: Color(0xFFFFD700), fontSize: 15, fontWeight: FontWeight.bold),
        textAlign: TextAlign.center,
      ),
    );
  }
}

class _ValCell extends StatelessWidget {
  final String text;
  final Color color;
  final bool bold;
  const _ValCell(this.text, this.color, {this.bold = false});

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 42,
      child: Text(
        text,
        style: TextStyle(
          color: color,
          fontSize: 15,
          fontWeight: bold ? FontWeight.bold : FontWeight.normal,
        ),
        textAlign: TextAlign.center,
      ),
    );
  }
}

// ── Modèle de résultat audit ──────────────────────────────────────────────────

class _CritereAudit {
  final String cle;
  final String label;
  final double moyTop3;
  final double moyHorsTop5;
  final double delta;
  final int    nbTop3;
  final int    nbHorsTop5;

  const _CritereAudit({
    required this.cle,
    required this.label,
    required this.moyTop3,
    required this.moyHorsTop5,
    required this.delta,
    required this.nbTop3,
    required this.nbHorsTop5,
  });

  // ★ v10.33 : sérialisation cache
  Map<String, dynamic> toJson() => {
    'cle': cle, 'label': label,
    'moyTop3': moyTop3, 'moyHorsTop5': moyHorsTop5,
    'delta': delta, 'nbTop3': nbTop3, 'nbHorsTop5': nbHorsTop5,
  };

  factory _CritereAudit.fromJson(Map<String, dynamic> j) => _CritereAudit(
    cle:         j['cle'] as String,
    label:       j['label'] as String,
    moyTop3:     (j['moyTop3'] as num).toDouble(),
    moyHorsTop5: (j['moyHorsTop5'] as num).toDouble(),
    delta:       (j['delta'] as num).toDouble(),
    nbTop3:      j['nbTop3'] as int,
    nbHorsTop5:  j['nbHorsTop5'] as int,
  );

  String get diagnostic {
    // ★ PC-15 / BL2-A17 — règle COMMUNE (ia_widgets_communs.dart).
    // Avant : comparaisons strictes `>` ; l'onglet Discipline utilisait `>=`.
    // Un delta de 8,0 exact était donc « Utile » ici et « Très utile » là.
    // Les 5 paliers et leurs libellés sont inchangés — seule la comparaison
    // est unifiée (convention `>=`, la plus permissive).
    return iaDiagnosticUtiliteCritere(delta);
  }

  Color get couleur {
    return iaCouleurDiagnosticUtiliteCritere(delta);
  }
}

// ── Extension toMap() sur ScoresCriteres ─────────────────────────────────────
extension ScoresCriteresMap on ScoresCriteres {
  Map<String, double> toMap() => {
    'f':  forme,
    'g':  gains,
    'r':  record,
    'c':  cote,
    'k':  constance,
    'v':  victoires,
    'd':  discipline,
    'ds': distSpec,
    'j':  jockey,
    'rp': repos,
    'hp': hippo,
    'en': entraineur,
    'el': elo,
    'tr': terrain,
    'dv': divergence,
    'pr': poidsRel,
    'pg': progression,
    'mc': mouvCote,
    'pd': placeDepart,
  };
}
