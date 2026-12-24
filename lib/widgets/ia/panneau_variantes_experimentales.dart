// ═══════════════════════════════════════════════════════════════════════════
//  PANNEAU DES VARIANTES MATHÉMATIQUES EXPÉRIMENTALES — LABORATOIRE IA
//
//  ── LACUNE MESURÉE, QUE CE PANNEAU COMBLE ─────────────────────────────────
//  `lib/services/recherche/variantes_mathematiques.dart` portait HUIT
//  fonctions pures. Cinq d'entre elles n'avaient AUCUN consommateur :
//    · `probabilitesVictoire` (softmax β, ARB-A11) : consommée seulement en
//      lecture par `diagnostic_probabilites_ia.dart` ;
//    · `probabilitesPaiementPlace` (Harville) : idem ;
//    · `positionsMusiqueVariante` (V-M3, ARB-A7) : AUCUN appelant ;
//    · `noteEloCentree` (V-E1, ARB-A8) : AUCUN appelant ;
//    · `estimerCoefficientsParVraisemblance` / `poidsPositifsNormalises` /
//      `verdictPlaceAvecEffectifInconnu` / `effectifMinimalComparaison` :
//      consommées par `panneau_v6_experimental.dart` (PC-11).
//
//  L'autorisation du 24/12/2026 confirme le raccordement des variantes déjà
//  prévues au Laboratoire IA, en distinguant STRICTEMENT :
//    ① implémentation et disponibilité expérimentale  → AUTORISÉ (ce panneau) ;
//    ② évaluation comparative                          → AUTORISÉ (ici) ;
//    ③ activation dans le moteur de production         → INTERDIT sans arbitrage.
//
//  ⚠️ CE PANNEAU N'ACTIVE RIEN. Il ne modifie ni les 19 poids, ni les seuils,
//     ni β = 1, ni λ = 0, ni les 18 coefficients externes, ni la formule S.
//     Il n'écrit AUCUN paramètre, ne lit aucune donnée de production, ne lance
//     aucun apprentissage. Ses entrées sont fournies par l'utilisateur.
//
//  ⚠️ AUCUN COEFFICIENT N'EST INVENTÉ : les constantes employées sont celles
//     du module de recherche, datées et citées (kBetaSoftmaxRecherche20261213).
// ═══════════════════════════════════════════════════════════════════════════

import 'package:flutter/material.dart';

import '../../services/recherche/variantes_mathematiques.dart'
    show
        kBetaSoftmaxRecherche20261213,
        noteEloCentree,
        positionsMusiqueVariante,
        probabilitesPaiementPlace,
        probabilitesVictoire;

class PanneauVariantesExperimentales extends StatefulWidget {
  const PanneauVariantesExperimentales({super.key});

  @override
  State<PanneauVariantesExperimentales> createState() =>
      _PanneauVariantesExperimentalesState();
}

class _PanneauVariantesExperimentalesState
    extends State<PanneauVariantesExperimentales> {
  static const Color _card = Color(0xFF111F30);
  static const Color _or = Color(0xFFFFD700);
  static const Color _gris = Colors.white54;

  /// Scores bruts de DÉMONSTRATION : quatre partants, valeurs saisies par
  /// l'utilisateur du panneau. Ce ne sont PAS des scores de production.
  final TextEditingController _scores =
      TextEditingController(text: '80, 58, 47, 30');

  /// Musique de démonstration au format PMU (jetons collés ou espacés).
  final TextEditingController _musique =
      TextEditingController(text: '1s2c3h0aDa(25)4m');

  /// Rating ELO de démonstration (0 ou négatif = note inconnue).
  final TextEditingController _rating = TextEditingController(text: '1500');

  /// Nombre de places payées demandé pour le placé.
  int _nbPlaces = 3;

  List<double> _lireScores() {
    final List<double> out = <double>[];
    for (final String brut in _scores.text.split(RegExp(r'[,;\s]+'))) {
      if (brut.isEmpty) continue;
      final double? v = double.tryParse(brut.replaceAll(',', '.'));
      if (v != null) out.add(v);
    }
    return out;
  }

  @override
  void dispose() {
    _scores.dispose();
    _musique.dispose();
    _rating.dispose();
    super.dispose();
  }

  static String _fmt(double v) => v.toStringAsFixed(4);

  @override
  Widget build(BuildContext context) {
    final List<double> scores = _lireScores();
    final Map<String, double> p = scores.isEmpty
        ? const <String, double>{}
        : probabilitesVictoire(<String, double>{
            for (int i = 0; i < scores.length; i++) '${i + 1}': scores[i],
          });
    final List<double> pPlaces = p.isEmpty
        ? const <double>[]
        : probabilitesPaiementPlace(p.values.toList(), _nbPlaces);
    final List<int> positions = positionsMusiqueVariante(_musique.text.trim());
    final double? rating = double.tryParse(_rating.text.replaceAll(',', '.'));
    final double? elo = rating == null ? null : noteEloCentree(rating);

    return Container(
      margin: const EdgeInsets.all(12),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: _card,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: _or.withValues(alpha: 0.25)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              const Icon(Icons.science_outlined, color: _or, size: 20),
              const SizedBox(width: 8),
              const Expanded(
                child: Text('Variantes mathématiques expérimentales',
                    style: TextStyle(
                        color: _or, fontWeight: FontWeight.bold, fontSize: 15)),
              ),
            ],
          ),
          const SizedBox(height: 6),
          const Text(
            'Ces variantes sont ISSUES DE LA RECHERCHE et restent HORS '
            'PRODUCTION. Ce panneau les rend disponibles et les met en regard '
            'les unes des autres ; il ne modifie aucun poids, aucun seuil, '
            'aucune décision.',
            style: TextStyle(color: _gris, fontSize: 12, height: 1.35),
          ),
          const SizedBox(height: 14),

          // ── ① ARB-A11 — softmax(β·C) ─────────────────────────────────────
          const Text('① Probabilités de victoire — softmax(β·C) [ARB-A11]',
              style: TextStyle(color: _or, fontSize: 12.5, fontWeight: FontWeight.bold)),
          const SizedBox(height: 4),
          TextField(
            controller: _scores,
            onChanged: (_) => setState(() {}),
            style: const TextStyle(color: Colors.white, fontSize: 13),
            decoration: const InputDecoration(
              labelText: 'Scores bruts (séparés par des virgules)',
              labelStyle: TextStyle(color: _gris, fontSize: 12),
              isDense: true,
            ),
          ),
          const SizedBox(height: 6),
          Text('β employé : $kBetaSoftmaxRecherche20261213 '
              '(constante datée de la recherche, non réestimée ici)',
              style: const TextStyle(color: _gris, fontSize: 11)),
          const SizedBox(height: 4),
          if (p.isEmpty)
            const Text('Aucun score saisi — aucune probabilité calculée.',
                style: TextStyle(color: Colors.white38, fontSize: 11.5))
          else
            for (final MapEntry<String, double> e in p.entries)
              _ligne('Partant ${e.key}', _fmt(e.value)),
          const SizedBox(height: 10),

          // ── ② Harville — probabilité de paiement placé ───────────────────
          Row(
            children: <Widget>[
              const Expanded(
                child: Text('② Probabilité de paiement placé — Harville',
                    style: TextStyle(color: _or, fontSize: 12.5, fontWeight: FontWeight.bold)),
              ),
              Text('$_nbPlaces places',
                  style: const TextStyle(color: _gris, fontSize: 11.5)),
              IconButton(
                onPressed: _nbPlaces > 1
                    ? () => setState(() => _nbPlaces--)
                    : null,
                icon: const Icon(Icons.remove_circle_outline, size: 18),
                color: _or,
              ),
              IconButton(
                onPressed: _nbPlaces < 4
                    ? () => setState(() => _nbPlaces++)
                    : null,
                icon: const Icon(Icons.add_circle_outline, size: 18),
                color: _or,
              ),
            ],
          ),
          if (pPlaces.isEmpty)
            const Text('Rien à calculer tant qu\'aucun score n\'est saisi.',
                style: TextStyle(color: Colors.white38, fontSize: 11.5))
          else
            for (int i = 0; i < pPlaces.length; i++)
              _ligne('Partant ${i + 1} placé', _fmt(pPlaces[i])),
          const SizedBox(height: 6),
          const Text(
            '⚠️ Harville surestime le paiement des favoris (80,7 % prévus '
            'contre 64,3 % payés, §7 de la recherche). Cette valeur est une '
            'APPROXIMATION documentée, jamais un verdict.',
            style: TextStyle(color: Colors.orangeAccent, fontSize: 10.5, height: 1.3),
          ),
          const Divider(color: Colors.white12, height: 24),

          // ── ③ Musique V-M3 ───────────────────────────────────────────────
          const Text('③ Lecture de la musique — variante V-M3 [ARB-A7]',
              style: TextStyle(color: _or, fontSize: 12.5, fontWeight: FontWeight.bold)),
          const SizedBox(height: 4),
          TextField(
            controller: _musique,
            onChanged: (_) => setState(() {}),
            style: const TextStyle(color: Colors.white, fontSize: 13),
            decoration: const InputDecoration(
              labelText: 'Musique (ex. 1s2c3h0aDa(25)4m)',
              labelStyle: TextStyle(color: _gris, fontSize: 12),
              isDense: true,
            ),
          ),
          const SizedBox(height: 6),
          _ligne('Positions lues', positions.isEmpty ? '—' : '$positions'),
          const Text(
            'V-M3 lit les suffixes d\'obstacle (s, c, o), compte T et R comme '
            'incidents (99) et rend 10 pour le jeton 0. Les parenthèses '
            'd\'année restent ignorées.',
            style: TextStyle(color: _gris, fontSize: 10.5, height: 1.3),
          ),
          const Divider(color: Colors.white12, height: 24),

          // ── ④ ELO centré ─────────────────────────────────────────────────
          const Text('④ Note ELO centrée — variante V-E1 [ARB-A8]',
              style: TextStyle(color: _or, fontSize: 12.5, fontWeight: FontWeight.bold)),
          const SizedBox(height: 4),
          TextField(
            controller: _rating,
            onChanged: (_) => setState(() {}),
            style: const TextStyle(color: Colors.white, fontSize: 13),
            decoration: const InputDecoration(
              labelText: 'Rating ELO (0 ou négatif = inconnu)',
              labelStyle: TextStyle(color: _gris, fontSize: 12),
              isDense: true,
            ),
          ),
          const SizedBox(height: 6),
          _ligne('Note ELO (0-100)', elo == null ? '—' : _fmt(elo)),
          const Text(
            'V-E1 centre le point neutre sur 1 500 (même pente que la formule '
            'actuelle : 1 point pour 8 points de rating) ; un cheval sans note '
            'vaut 50.',
            style: TextStyle(color: _gris, fontSize: 10.5, height: 1.3),
          ),
          const Divider(color: Colors.white12, height: 24),
          const Text(
            '⚠️ AUCUNE DE CES VALEURS N\'EST UNE DÉCISION DE PRODUCTION. '
            'Le passage au moteur reste soumis à un arbitrage explicite '
            '(ARB-A11, ARB-A7, ARB-A8). La neutralité 1,00 et les scénarios '
            '1,40 / 1,30 / 0,00 ne sont ni lus ni touchés ici.',
            style: TextStyle(color: Colors.orangeAccent, fontSize: 10.5, height: 1.3),
          ),
        ],
      ),
    );
  }

  Widget _ligne(String label, String valeur) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 2),
        child: Row(
          children: <Widget>[
            Expanded(
                child: Text(label,
                    style: const TextStyle(color: _gris, fontSize: 12))),
            Text(valeur,
                style: const TextStyle(color: Colors.white, fontSize: 13)),
          ],
        ),
      );
}
