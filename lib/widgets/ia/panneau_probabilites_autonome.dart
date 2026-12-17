// ═══════════════════════════════════════════════════════════════════════════
//  §11 — PANNEAU AUTONOME DES PROBABILITÉS `3 MODES × 4 RÉFÉRENCES`
//
//  Comme `PanneauMatriceAutonome` (PC-19), ce panneau porte lui-même sa
//  lecture : les consommateurs qui n'ont pas la cohorte en main (IA Stats,
//  Audit, ROI, performances) l'insèrent sans dupliquer lecture, attente ni
//  gestion d'erreur.
//
//  ⚠️ La lecture est déclenchée UNE SEULE FOIS par montage, jamais à chaque
//     `setState` de l'écran hôte.
// ═══════════════════════════════════════════════════════════════════════════

import 'package:flutter/material.dart';

import '../../data/connaissances/_adapters/depot_sqlite.dart' show DepotSqlite;
import '../../data/connaissances/_adapters/pont_elo.dart' show PontElo;
import '../../services/laboratoire/service_probabilites_trois_modes.dart';
import '../../services/recherche/raccordement_seuils_d4.dart'
    show TableServie, servirTableDecisionnelle;
import '../../services/recherche/seuils_decisionnels_d4.dart'
    show TableCalibrationDecisionnelle;
import 'panneau_probabilites_trois_modes.dart';

class PanneauProbabilitesAutonome extends StatefulWidget {
  const PanneauProbabilitesAutonome({super.key, this.limite = 200});

  /// Borne du nombre de courses lues. ⚠️ Toujours PUBLIÉE par le panneau :
  /// une borne silencieuse laisserait croire à une cohorte complète.
  final int limite;

  @override
  State<PanneauProbabilitesAutonome> createState() =>
      _PanneauProbabilitesAutonomeState();
}

class _PanneauProbabilitesAutonomeState
    extends State<PanneauProbabilitesAutonome> {
  static const Color _card = Color(0xFF111F30);

  CohortesProbabilitesTroisModes? _cohorte;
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
      setState(() => _cohorte =
          CohortesProbabilitesTroisModes.indisponible(
        kMotifProbaDepotIndisponible,
        table: _tableLivree(),
        tableServie: _servieLivree(),
      ));
      return;
    }
    setState(() => _chargement = true);
    final CohortesProbabilitesTroisModes c =
        await lireProbabilitesTroisModes(depot: depot, limite: widget.limite);
    if (!mounted) return;
    setState(() {
      _chargement = false;
      _cohorte = c;
    });
  }

  /// Table LIVRÉE, construite par la SEULE fabrique officielle.
  ///
  /// ⚠️ Utilisée par le chemin « dépôt non ouvert » : ce chemin doit publier
  ///    une cohorte INDISPONIBLE mais avec sa provenance, pas un objet
  ///    partiel. Aucune table alternative n'est fabriquée ici.
  static TableCalibrationDecisionnelle _tableLivree() =>
      TableCalibrationDecisionnelle.livree();

  static TableServie _servieLivree() => servirTableDecisionnelle();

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
            Text('Lecture des probabilités 3 × 4…',
                style: TextStyle(color: Colors.white54, fontSize: 12)),
          ],
        ),
      );
    }
    final CohortesProbabilitesTroisModes? c = _cohorte;
    if (c == null) return const SizedBox.shrink();
    return PanneauProbabilitesTroisModes(cohorte: c);
  }
}
