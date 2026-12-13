// ══════════════════════════════════════════════════════════════════════════════
//  ia_tab_verification_gains.dart — Audit : vérification des paris Placé (É10)
//
//  LECTURE SEULE. Cet onglet LISTE ; il ne modifie aucun ticket, aucun verdict,
//  aucun gain, aucune statistique, aucun paramètre de l'IA.
//
//   1. Tickets Simple Placé / Gagnant+Placé déjà enregistrés dont le verdict ou
//      le gain ne concorde pas avec les données officielles connues
//      (`recensement_tickets_place.dart`).
//   2. Écart entre le « bon conseil » de la mémoire IA (rang ≤ 3) et les places
//      réellement payées (`variante_bon_conseil_place.dart`).
// ══════════════════════════════════════════════════════════════════════════════

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../models/pmu_models.dart';
import '../../providers/pmu_provider.dart';
import '../../services/alert_service.dart';
import '../../services/arrivee_officielle_service.dart';
import '../../services/ia_memory_service.dart';
import '../../services/recensement_tickets_place.dart';
import '../../services/resultat_officiel_repository.dart';
import '../../services/variante_bon_conseil_place.dart';

class IaTabVerificationGains extends StatefulWidget {
  /// Sources injectables pour les tests ; par défaut, les données réelles.
  final Iterable<TrackedCourse>? suivis;
  final Iterable<UserPrediction>? paris;

  const IaTabVerificationGains({super.key, this.suivis, this.paris});

  @override
  State<IaTabVerificationGains> createState() => _IaTabVerificationGainsState();
}

class _IaTabVerificationGainsState extends State<IaTabVerificationGains> {
  static const _card = Color(0xFF132035);
  bool _pret = false;

  @override
  void initState() {
    super.initState();
    _charger();
  }

  Future<void> _charger() async {
    // Chargements en lecture : aucun réseau, aucune écriture.
    await ArriveeOfficielleService.instance.charger();
    await ResultatOfficielRepository.instance.charger();
    if (mounted) setState(() => _pret = true);
  }

  Iterable<UserPrediction> _parisDuProfil(BuildContext context) {
    if (widget.paris != null) return widget.paris!;
    try {
      return Provider.of<PmuProvider>(context, listen: false).predictions;
    } on ProviderNotFoundException {
      return const <UserPrediction>[];
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!_pret) {
      return const Center(child: CircularProgressIndicator());
    }
    final r = recenserTicketsPlace(
      suivis: widget.suivis ?? AlertService.instance.trackedCourses.values,
      paris: _parisDuProfil(context),
    );
    final e = mesurerEcartPlaceMemoireIa(
        IaMemoryService.instance.historiqueCompletAvecResultat);

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        _titre('🎫 Tickets Placé déjà enregistrés'),
        const SizedBox(height: 8),
        _bloc([
          _ligne('Tickets Placé examinés', '${r.nbExamines}'),
          _ligne('Sans arrivée exploitable', '${r.nbNonExaminables}'),
          _ligne('À vérifier', '${r.concernes.length}',
              couleur: r.concernes.isEmpty ? Colors.white : Colors.orange),
        ]),
        const SizedBox(height: 8),
        if (r.concernes.isEmpty)
          _note('Aucun écart relevé sur les tickets examinés.')
        else
          ...r.concernes.map(_carteTicket),
        const SizedBox(height: 8),
        _note('Aucun ticket n\'est modifié ni recalculé par cet écran. Deux '
            'défauts corrigés (places payées selon les inscrits ; rapport du '
            'cheval joué) ont pu laisser un verdict ou un gain erroné sur des '
            'tickets enregistrés auparavant. Toute régularisation reste une '
            'décision de l\'utilisateur, ticket par ticket.'),
        const SizedBox(height: 20),
        _titre('🧠 Mémoire IA : « bon conseil » et places payées'),
        const SizedBox(height: 8),
        _bloc([
          _ligne('Conseils Placé résolus', '${e.nbExamines}'),
          _ligne('Comptés réussis (rang ≤ 3)', '${e.nbBonsHistorique}'),
          _ligne('À une place payée (règlement)', '${e.nbBonsReglement}'),
          _ligne('Nombre d\'inscrits inconnu', '${e.nbNonVerifiables}'),
          _ligne('Réussis mais non payés', '${e.reussisNonPayes.length}',
              couleur:
                  e.reussisNonPayes.isEmpty ? Colors.white : Colors.orange),
        ]),
        const SizedBox(height: 8),
        _note('Le PMU paie deux places de 4 à 7 chevaux inscrits, trois à '
            'partir de 8. La mémoire IA compte un Simple Placé ou un '
            'Gagnant+Placé comme réussi dès la 3e place, quel que soit le '
            'champ. Cette règle d\'apprentissage n\'est pas modifiée : la '
            'mesure ci-dessus est en lecture seule.'),
      ],
    );
  }

  Widget _carteTicket(TicketPlaceConcerne t) => Container(
        margin: const EdgeInsets.only(bottom: 8),
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: _card,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: Colors.orange.withValues(alpha: 0.35)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('${t.courseKey} · ${t.typePari} · N°${t.numero}',
                style: const TextStyle(
                    color: Colors.white,
                    fontSize: 15,
                    fontWeight: FontWeight.w600)),
            const SizedBox(height: 4),
            Text(t.libelleMotif,
                style: const TextStyle(color: Colors.orange, fontSize: 14)),
            const SizedBox(height: 4),
            Wrap(spacing: 14, runSpacing: 2, children: [
              _petit('Rang : ${t.rang ?? '—'}'),
              _petit('Inscrits : ${t.nbInscrits ?? 'inconnu'}'),
              _petit(t.source == 'suivi' ? 'Mes Paris' : 'Profil'),
              if (t.gainEnregistre != null)
                _petit('Gain enregistré : '
                    '${t.gainEnregistre!.toStringAsFixed(2)} €'),
              if (t.netOfficiel != null)
                _petit('Net officiel : ${t.netOfficiel!.toStringAsFixed(2)} €'),
            ]),
            const SizedBox(height: 4),
            _petit('Preuve : ${t.libellePreuve}'),
          ],
        ),
      );

  Widget _petit(String s) =>
      Text(s, style: const TextStyle(color: Colors.white54, fontSize: 13));

  Widget _titre(String t) => Text(t,
      style: const TextStyle(
          color: Colors.white, fontSize: 17, fontWeight: FontWeight.bold));

  Widget _bloc(List<Widget> lignes) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        decoration: BoxDecoration(
            color: _card, borderRadius: BorderRadius.circular(12)),
        child: Column(children: lignes),
      );

  Widget _ligne(String label, String valeur, {Color couleur = Colors.white}) =>
      Padding(
        padding: const EdgeInsets.symmetric(vertical: 3),
        child: Row(children: [
          Expanded(
              child: Text(label,
                  style:
                      const TextStyle(color: Colors.white70, fontSize: 14))),
          const SizedBox(width: 8),
          Text(valeur,
              style: TextStyle(
                  color: couleur, fontSize: 16, fontWeight: FontWeight.bold)),
        ]),
      );

  Widget _note(String s) => Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: 0.04),
          borderRadius: BorderRadius.circular(10),
        ),
        child:
            Text(s, style: const TextStyle(color: Colors.white38, fontSize: 13)),
      );
}
