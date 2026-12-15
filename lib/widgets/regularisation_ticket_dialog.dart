// ═══════════════════════════════════════════════════════════════════════════
//  ARB-57.2 — DIALOGUE DE RÉGULARISATION MANUELLE D'UN TICKET
//
//  ───────────────────────────────────────────────────────────────────────────
//  CE QUE CET ÉCRAN MONTRE, ET DANS QUEL ORDRE — LE §1 LE FIXE
//  ───────────────────────────────────────────────────────────────────────────
//    ① la PREUVE officielle à renseigner (nature, référence, description) ;
//    ② l'ANCIEN verdict et le NOUVEAU, côte à côte ;
//    ③ le GAIN et le REMBOURSEMENT, TOUJOURS SÉPARÉS — jamais un total qui les
//       confondrait, ce qui ferait payer un impôt sur une mise rendue ;
//    ④ la CONFIRMATION explicite, par un nom saisi ;
//    ⑤ le RÉSULTAT RÉEL de l'opération, tel que le service le rend ;
//    ⑥ le JOURNAL des opérations de ce ticket ;
//    ⑦ l'ANNULATION effective, proposée seulement s'il y a lieu.
//
//  ───────────────────────────────────────────────────────────────────────────
//  CE QUE CET ÉCRAN NE FAIT PAS
//  ───────────────────────────────────────────────────────────────────────────
//  • Il ne CALCULE aucun montant. Il affiche `ancien` et `nouveau`, produits
//    par le service à partir du verdict du moteur B-3.
//  • Il n'ÉCRIT rien lui-même. Il demande, affiche ce qui revient, et rien de
//    plus. Un écran qui écrirait financièrement serait un second chemin.
//  • Il ne présente JAMAIS une opération comme réussie avant que le service ne
//    l'ait confirmée par relecture du disque.
//
//  ⚠️ UNE ABSENCE N'EST PAS UN ZÉRO. Partout où un montant peut être `null`,
//     l'affichage écrit « absent » — jamais « 0,00 € ». La distinction est
//     portée jusqu'à l'écran, sinon elle serait perdue au dernier mètre.
// ═══════════════════════════════════════════════════════════════════════════

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../providers/pmu_provider.dart';
import '../../services/regularisation_ticket.dart';
import '../../services/service_regularisation_ticket.dart';

const Color _kFond = Color(0xFF0B1524);
const Color _kCarte = Color(0xFF12202F);
const Color _kBordure = Color(0xFF23374A);
const Color _kAccent = Color(0xFF64B5F6);
const Color _kGain = Color(0xFF4CAF7D);
const Color _kPerte = Color(0xFFEF5350);
const Color _kAlerte = Color(0xFFFFB300);

/// Ouvre le dialogue de régularisation pour le ticket [idTicket].
Future<void> ouvrirDialogueRegularisation(
  BuildContext context, {
  required String idTicket,
  required String nomCourse,
}) =>
    showDialog<void>(
      context: context,
      // ⚠️ Le dialogue tient dans une boîte bornée et défile : il n'a pas
      //    besoin de `isScrollControlled`, qui n'existe pas dans cette
      //    signature. Le `SingleChildScrollView` interne suffit et évite un
      //    dépassement sur les petits écrans.
      builder: (_) => DialogueRegularisationTicket(
        idTicket: idTicket,
        nomCourse: nomCourse,
      ),
    );

class DialogueRegularisationTicket extends StatefulWidget {
  final String idTicket;
  final String nomCourse;

  const DialogueRegularisationTicket({
    super.key,
    required this.idTicket,
    required this.nomCourse,
  });

  @override
  State<DialogueRegularisationTicket> createState() =>
      _DialogueRegularisationTicketState();
}

class _DialogueRegularisationTicketState
    extends State<DialogueRegularisationTicket> {
  final TextEditingController _nature =
      TextEditingController(text: 'rapportOfficiel');
  final TextEditingController _reference = TextEditingController();
  final TextEditingController _description = TextEditingController();
  final TextEditingController _confirmation = TextEditingController();

  bool _enCours = false;
  ResultatRegularisationRaccordee? _preparation;
  ResultatRegularisationRaccordee? _issue;

  /// Le journal du ticket, relu pour l'affichage.
  EntreeJournalRegularisation? _derniereEntree;

  @override
  void initState() {
    super.initState();
    _rafraichirJournal();
  }

  @override
  void dispose() {
    _nature.dispose();
    _reference.dispose();
    _description.dispose();
    _confirmation.dispose();
    super.dispose();
  }

  PmuProvider get _provider => context.read<PmuProvider>();

  void _rafraichirJournal() {
    final service = _provider.serviceRegularisation;
    final e = service.dernierePour(widget.idTicket);
    if (mounted) setState(() => _derniereEntree = e);
  }

  Future<void> _preparer() async {
    setState(() {
      _enCours = true;
      _issue = null;
    });
    final service = _provider.serviceRegularisation;
    // ⚠️ La restauration est IDEMPOTENTE : si `main()` l'a déjà faite, cet
    //    appel rend immédiatement. Elle garantit que le journal affiché et
    //    utilisé est celui du disque, même si l'écran est le premier ouvert.
    await service.restaurerAuDemarrage();

    final r = await service.preparer(
      idTicket: widget.idTicket,
      preuve: PreuveOfficielleRegularisation(
        nature: _nature.text,
        reference: _reference.text,
        description: _description.text,
      ),
    );
    if (!mounted) return;
    setState(() {
      _preparation = r;
      _enCours = false;
    });
    _rafraichirJournal();
  }

  Future<void> _appliquer() async {
    final prep = _preparation;
    if (prep == null || !prep.estPreteAConfirmer) return;
    setState(() => _enCours = true);

    final r = await _provider.serviceRegularisation.appliquer(
      preparation: prep,
      confirmePar: _confirmation.text,
    );
    if (!mounted) return;
    setState(() {
      _issue = r;
      _enCours = false;
      // Une préparation consommée n'est plus présentée comme applicable : la
      // relancer demanderait une relecture, ce qui est le comportement voulu.
      if (r.estAppliquee) _preparation = null;
    });
    _rafraichirJournal();
  }

  Future<void> _annuler() async {
    setState(() => _enCours = true);
    final r = await _provider.serviceRegularisation.annuler(
      idTicket: widget.idTicket,
      confirmePar: _confirmation.text,
    );
    if (!mounted) return;
    setState(() {
      _issue = r;
      _enCours = false;
    });
    _rafraichirJournal();
  }

  @override
  Widget build(BuildContext context) {
    final annulable =
        _provider.serviceRegularisation.derniereAnnulablePour(widget.idTicket);

    return Dialog(
      backgroundColor: _kFond,
      insetPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 24),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 520, maxHeight: 720),
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(18),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(children: [
                const Icon(Icons.fact_check_outlined, color: _kAccent, size: 22),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text('Régularisation manuelle',
                          style: TextStyle(
                              color: Colors.white,
                              fontSize: 16,
                              fontWeight: FontWeight.bold)),
                      Text(widget.nomCourse,
                          style: const TextStyle(
                              color: Colors.white54, fontSize: 12)),
                    ],
                  ),
                ),
                IconButton(
                  onPressed: () => Navigator.of(context).pop(),
                  icon: const Icon(Icons.close, color: Colors.white54, size: 20),
                ),
              ]),
              const SizedBox(height: 4),
              const Text(
                'Une régularisation corrige un verdict financier FAUX sur un '
                'ticket déjà enregistré. Elle n\'apprend rien, n\'ajuste aucun '
                'poids et ne modifie aucune décision.',
                style: TextStyle(color: Colors.white38, fontSize: 11.5, height: 1.4),
              ),
              const SizedBox(height: 14),

              // ── ① PREUVE OFFICIELLE ──────────────────────────────────────
              _titre('① Preuve officielle'),
              _champ(_nature, 'Nature (ex. rapportOfficiel)'),
              const SizedBox(height: 8),
              _champ(_reference, 'Référence vérifiable'),
              const SizedBox(height: 8),
              _champ(_description, 'Description de la preuve', maxLines: 2),

              const SizedBox(height: 14),
              SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  onPressed: _enCours ? null : _preparer,
                  icon: _enCours
                      ? const SizedBox(
                          width: 14,
                          height: 14,
                          child: CircularProgressIndicator(
                              strokeWidth: 2, color: Colors.white))
                      : const Icon(Icons.search, size: 18),
                  label: Text(_preparation == null
                      ? 'Vérifier le verdict officiel'
                      : 'Revérifier'),
                  style: FilledButton.styleFrom(
                    backgroundColor: _kAccent,
                    foregroundColor: Colors.black87,
                  ),
                ),
              ),

              // ── ② ANCIEN / NOUVEAU ──────────────────────────────────────
              if (_preparation != null) ...[
                const SizedBox(height: 16),
                ..._blocVerdict(_preparation!),
              ],

              // ── ④ CONFIRMATION + ⑤ RÉSULTAT ─────────────────────────────
              if (_preparation?.estPreteAConfirmer == true) ...[
                const SizedBox(height: 14),
                _titre('④ Confirmation'),
                const Text(
                  'Saisissez votre nom pour confirmer. Sans nom, aucune '
                  'écriture n\'aura lieu.',
                  style: TextStyle(color: Colors.white38, fontSize: 11.5),
                ),
                const SizedBox(height: 6),
                _champ(_confirmation, 'Votre nom (confirmation explicite)'),
                const SizedBox(height: 10),
                Row(children: [
                  Expanded(
                    child: FilledButton.icon(
                      onPressed: _enCours ? null : _appliquer,
                      icon: const Icon(Icons.check, size: 18),
                      label: const Text('Confirmer et appliquer'),
                      style: FilledButton.styleFrom(
                        backgroundColor: _kGain,
                        foregroundColor: Colors.black87,
                      ),
                    ),
                  ),
                ]),
              ],

              if (_issue != null) ...[
                const SizedBox(height: 14),
                _blocIssue(_issue!),
              ],

              // ── ⑥ JOURNAL ───────────────────────────────────────────────
              if (_derniereEntree != null) ...[
                const SizedBox(height: 16),
                _titre('⑥ Journal de ce ticket'),
                _blocJournal(_derniereEntree!),
              ],

              // ── ⑦ ANNULATION ────────────────────────────────────────────
              if (annulable != null) ...[
                const SizedBox(height: 14),
                _titre('⑦ Annulation'),
                const Text(
                  'L\'annulation restaure l\'état antérieur. Elle est refusée '
                  'si les montants du ticket ont été modifiés depuis : elle '
                  'n\'écrase jamais une modification légitime.',
                  style: TextStyle(color: Colors.white38, fontSize: 11.5),
                ),
                const SizedBox(height: 8),
                OutlinedButton.icon(
                  onPressed: _enCours ? null : _annuler,
                  icon: const Icon(Icons.undo, size: 18, color: _kAlerte),
                  label: Text(
                    'Annuler la régularisation du '
                    '${_dateLisible(annulable.horodatage)}',
                    style: const TextStyle(color: _kAlerte),
                  ),
                  style: OutlinedButton.styleFrom(
                    side: const BorderSide(color: _kAlerte, width: 1),
                    minimumSize: const Size(double.infinity, 44),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  // ── ÉLÉMENTS D'AFFICHAGE ──────────────────────────────────────────────────

  Widget _titre(String t) => Padding(
        padding: const EdgeInsets.only(bottom: 6),
        child: Text(t,
            style: const TextStyle(
                color: Colors.white70,
                fontSize: 12,
                fontWeight: FontWeight.w700,
                letterSpacing: 0.3)),
      );

  Widget _champ(TextEditingController c, String label, {int maxLines = 1}) =>
      TextField(
        controller: c,
        maxLines: maxLines,
        style: const TextStyle(color: Colors.white, fontSize: 13),
        decoration: InputDecoration(
          labelText: label,
          labelStyle: const TextStyle(color: Colors.white38, fontSize: 12),
          filled: true,
          fillColor: _kCarte,
          isDense: true,
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(8),
            borderSide: const BorderSide(color: _kBordure),
          ),
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(8),
            borderSide: const BorderSide(color: _kBordure),
          ),
        ),
      );

  /// ② L'ANCIEN ET LE NOUVEAU, CÔTE À CÔTE, GAIN ET REMBOURSEMENT SÉPARÉS.
  List<Widget> _blocVerdict(ResultatRegularisationRaccordee r) {
    if (!r.estPreteAConfirmer) {
      // Pas de proposition : on nomme la CAUSE, jamais un « rien à faire »
      // implicite. Une absence d'information n'est pas une correction.
      return <Widget>[
        _titre('② Verdict officiel'),
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: _kCarte,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: _kBordure),
          ),
          child: Text(
            r.explication,
            style: const TextStyle(
                color: Colors.white70, fontSize: 12.5, height: 1.4),
          ),
        ),
      ];
    }

    final a = r.ancien!;
    final n = r.nouveau!;
    return <Widget>[
      _titre('② Ancien et nouveau verdict'),
      Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: _kCarte,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: _kBordure),
        ),
        child: Column(children: [
          _ligneVerdict('ANCIEN', a.montantOfficielPmu, a.remboursementPmu,
              Colors.white54),
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 8),
            child: Divider(height: 1, color: _kBordure),
          ),
          _ligneVerdict('NOUVEAU', n.montantOfficielPmu, n.remboursementPmu,
              Colors.white),
        ]),
      ),
      if (r.verdict != null) ...[
        const SizedBox(height: 6),
        Text(
          'Verdict du moteur officiel : ${r.verdict!.etat.name}'
          '${r.verdict!.motif == null ? '' : ' — motif : ${r.verdict!.motif!.name}'}',
          style: const TextStyle(color: Colors.white38, fontSize: 11),
        ),
      ],
    ];
  }

  /// GAIN et REMBOURSEMENT sur DEUX lignes distinctes. Jamais de total.
  Widget _ligneVerdict(
      String etiquette, double? gain, double? remb, Color couleurEtiquette) {
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text(etiquette,
          style: TextStyle(
              color: couleurEtiquette,
              fontSize: 11,
              fontWeight: FontWeight.w700,
              letterSpacing: 0.5)),
      const SizedBox(height: 4),
      Row(children: [
        Expanded(
          child: _montant(
            'Gain gagné',
            gain,
            gain != null && gain > 0 ? _kGain : Colors.white70,
          ),
        ),
        Expanded(
          child: _montant(
            'Remboursement',
            remb,
            remb != null && remb > 0 ? const Color(0xFF64B5F6) : Colors.white70,
          ),
        ),
      ]),
    ]);
  }

  Widget _montant(String label, double? v, Color couleur) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label,
              style: const TextStyle(color: Colors.white38, fontSize: 10.5)),
          const SizedBox(height: 2),
          Text(
            // ⚠️ « ABSENT » ET NON « 0,00 € » : ce sont deux informations
            //    différentes, et les confondre transformerait une absence de
            //    preuve en perte établie.
            v == null ? 'absent' : '${v.toStringAsFixed(2)} €',
            style: TextStyle(
                color: couleur, fontSize: 15, fontWeight: FontWeight.bold),
          ),
        ],
      );

  /// ⑤ LE RÉSULTAT RÉEL — jamais un succès supposé.
  Widget _blocIssue(ResultatRegularisationRaccordee r) {
    final bool ok = r.estAppliquee ||
        r.issue == IssueRegularisationRaccordee.annulationAppliquee;
    final Color c = ok
        ? _kGain
        : (r.issue == IssueRegularisationRaccordee.sansChangement
            ? Colors.white70
            : _kPerte);
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: c.withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: c.withValues(alpha: 0.55)),
      ),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Icon(ok ? Icons.check_circle : Icons.info_outline, color: c, size: 18),
        const SizedBox(width: 9),
        Expanded(
          child: Text(r.explication,
              style: TextStyle(color: c, fontSize: 12.5, height: 1.4)),
        ),
      ]),
    );
  }

  /// ⑥ LE JOURNAL — ce qui a été fait, quand, sur quelle preuve.
  Widget _blocJournal(EntreeJournalRegularisation e) {
    String m(double? v) => v == null ? 'absent' : '${v.toStringAsFixed(2)} €';
    final statut = e.annulee
        ? 'ANNULÉE${e.annulationAppliquee ? '' : ' (annulation non confirmée)'}'
        : (e.statut == StatutOperationJournal.appliquee
            ? 'APPLIQUÉE'
            : 'INTERROMPUE (${e.statut.name})');
    final Color c = e.annulee
        ? _kAlerte
        : (e.statut == StatutOperationJournal.appliquee ? _kGain : _kAlerte);
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: _kCarte,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: _kBordure),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
            decoration: BoxDecoration(
              color: c.withValues(alpha: 0.16),
              borderRadius: BorderRadius.circular(4),
            ),
            child: Text(statut,
                style: TextStyle(
                    color: c, fontSize: 9.5, fontWeight: FontWeight.bold)),
          ),
          const SizedBox(width: 8),
          Text(_dateLisible(e.horodatage),
              style: const TextStyle(color: Colors.white38, fontSize: 10.5)),
        ]),
        const SizedBox(height: 7),
        Text(
          'Avant — gain ${m(e.avant.montantOfficielPmu)}, '
          'remboursement ${m(e.avant.remboursementPmu)}',
          style: const TextStyle(color: Colors.white54, fontSize: 11.5),
        ),
        Text(
          'Après — gain ${m(e.apres.montantOfficielPmu)}, '
          'remboursement ${m(e.apres.remboursementPmu)}',
          style: const TextStyle(color: Colors.white70, fontSize: 11.5),
        ),
        const SizedBox(height: 6),
        Text(
          'Preuve : ${e.preuve.nature} — ${e.preuve.reference}\n'
          'Confirmée par : ${e.confirmePar}',
          style: const TextStyle(
              color: Colors.white38, fontSize: 10.5, height: 1.35),
        ),
      ]),
    );
  }

  static String _dateLisible(DateTime d) {
    String deux(int v) => v.toString().padLeft(2, '0');
    return '${deux(d.day)}/${deux(d.month)}/${d.year} '
        '${deux(d.hour)}:${deux(d.minute)}';
  }
}
