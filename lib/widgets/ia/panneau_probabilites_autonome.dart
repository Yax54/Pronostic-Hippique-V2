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
// ★ ANOMALIE 1 (§3.3) — le panneau LIT l'état décisionnel de production ; il
//   ne calcule rien et n'écrit rien. Les deux symboles sont les mêmes que
//   ceux du service de lecture : aucune formule locale.
import '../../services/ia_memory_service.dart' show IaMemoryService;
import '../../services/recherche/raccordement_seuils_d4.dart'
    show TableServie, servirTableDecisionnelle;
import '../../services/recherche/score_brut_v6.dart' show poidsV6Projetes;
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

  /// La table SERVIE à cet instant, avec l'état décisionnel réel.
  ///
  /// ★ ANOMALIE 1 (§3.3) — cet appel était NU : ni magasin, ni pondérations.
  ///   Le chemin « dépôt non ouvert » publiait donc la provenance d'une table
  ///   livrée alors qu'une calibration réestimée pouvait être en vigueur. Il
  ///   résout désormais le magasin effectif et les pondérations canoniques,
  ///   exactement comme le service de lecture — un seul état, deux chemins.
  static TableServie _servieLivree() => servirTableDecisionnelle(
        magasin: IaMemoryService.instance.magasinCalibrationEffectif(),
        ponderationsCourantes:
            poidsV6Projetes(IaMemoryService.instance.thetaV6),
      );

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
