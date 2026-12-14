// ═══════════════════════════════════════════════════════════════════════════
//  PC-19 — PANNEAU AUTONOME DE LA MATRICE `3 MODES × 4 RÉFÉRENCES`
//
//  Certains consommateurs n'ont pas la cohorte en main au moment d'afficher
//  (audit, ROI, performances). Plutôt que de dupliquer dans chacun une
//  lecture, une attente et une gestion d'erreur — trois occasions de diverger
//  —, ce panneau porte la lecture lui-même et délègue l'affichage à
//  [PanneauMatriceTroisModes], qui reste l'unique format d'affichage.
//
//  ⚠️ La lecture est déclenchée UNE SEULE FOIS par montage, jamais à chaque
//     `setState` de l'écran hôte. Un consommateur qui se reconstruit
//     fréquemment ne doit pas relire la base à chaque fois.
// ═══════════════════════════════════════════════════════════════════════════

import 'package:flutter/material.dart';

import '../../data/connaissances/_adapters/depot_sqlite.dart' show DepotSqlite;
import '../../data/connaissances/_adapters/pont_elo.dart' show PontElo;
import '../../services/laboratoire/agenceur_cohorte_pc19.dart';
import 'panneau_matrice_trois_modes.dart';

class PanneauMatriceAutonome extends StatefulWidget {
  const PanneauMatriceAutonome({super.key, this.limite = 200});

  /// Borne du nombre de courses lues. ⚠️ Toujours PUBLIÉE par le panneau ;
  /// une borne silencieuse laisserait croire à une cohorte complète.
  final int limite;

  @override
  State<PanneauMatriceAutonome> createState() => _PanneauMatriceAutonomeState();
}

class _PanneauMatriceAutonomeState extends State<PanneauMatriceAutonome> {
  static const Color _card = Color(0xFF111F30);

  CohorteTroisModes? _cohorte;
  bool _chargement = false;
  bool _lance = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _charger());
  }

  Future<void> _charger() async {
    if (_lance) return;
    _lance = true;
    final DepotSqlite? depot = PontElo.instance.depotPourSauvegarde;
    if (depot == null) {
      if (!mounted) return;
      setState(() => _cohorte = const CohorteTroisModes.indisponible(
          kMotifAgenceurDepotIndisponible));
      return;
    }
    setState(() => _chargement = true);
    final CohorteTroisModes c =
        await lireCohorteTroisModes(depot: depot, limite: widget.limite);
    if (!mounted) return;
    setState(() {
      _chargement = false;
      _cohorte = c;
    });
  }

  @override
  Widget build(BuildContext context) {
    if (_chargement) {
      return Container(
        margin: const EdgeInsets.symmetric(vertical: 12),
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: _card,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: Colors.white12),
        ),
        child: const Row(
          children: <Widget>[
            SizedBox(
                width: 16,
                height: 16,
                child: CircularProgressIndicator(strokeWidth: 2)),
            SizedBox(width: 10),
            Text('Lecture de la cohorte 3 × 4…',
                style: TextStyle(color: Colors.white54, fontSize: 12)),
          ],
        ),
      );
    }
    final CohorteTroisModes? c = _cohorte;
    if (c == null) {
      return const SizedBox.shrink();
    }
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 12),
      child: PanneauMatriceTroisModes(cohorte: c),
    );
  }
}
