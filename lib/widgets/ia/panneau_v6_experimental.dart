// ═══════════════════════════════════════════════════════════════════════════
//  PC-11 — PANNEAU DU MÉCANISME EXPÉRIMENTAL V6
//
//  ★ LA LACUNE MESURÉE, QUE CE PANNEAU COMBLE
//
//    `estimerCoefficientsParVraisemblance` (variante V6, logit conditionnel
//    pénalisé) et `effectifMinimalComparaison` étaient IMPLÉMENTÉS et TESTÉS,
//    mais n'avaient AUCUN consommateur de production — mesuré :
//      grep -rn "estimerCoefficientsParVraisemblance|effectifMinimalComparaison"
//    ne rendait que `variantes_mathematiques.dart` et son test.
//
//    Le Laboratoire ne pouvait donc pas exploiter la seule mesure d'effectif
//    dont il dispose avant de lancer une comparaison : il pouvait comparer,
//    mais pas dire COMBIEN de courses il lui faudrait pour que l'écart observé
//    soit démontrable.
//
//  ⚠️ CE PANNEAU N'ACTIVE RIEN. Il ne modifie ni les 19 poids, ni les seuils,
//     ni `β = 1`, ni `λ = 0`, ni les 18 coefficients externes désactivés, ni la
//     formule S. Il n'écrit aucun paramètre, ne migre rien, ne touche à aucun
//     apprentissage de production. Il CALCULE et AFFICHE, hors production.
//
//  ⚠️ L'INDÉPENDANCE DU LABORATOIRE EST STRUCTURELLE, PAS DÉCLARATIVE : ce
//     fichier n'est importé par AUCUN service de décision de production. Il ne
//     vit que sous `lib/widgets/ia/`, monté par un écran de laboratoire, et il
//     importe en LECTURE SEULE le module de variantes — jamais l'inverse.
//
//  ⚠️ LES TROIS PROTECTIONS STATISTIQUES SONT ICI, ET ELLES SONT RESPECTÉES :
//     · Bonferroni : le niveau corrigé est calculé à partir du nombre RÉEL de
//       comparaisons, jamais d'un nombre supposé ;
//     · neutralité 1,00 : aucun multiplicateur n'est produit ni changé ;
//     · scénarios 1,40 / 1,30 / 0,00 : ils ne sont ni lus ni touchés ici.
// ═══════════════════════════════════════════════════════════════════════════

import 'package:flutter/material.dart';

import '../../services/recherche/variantes_mathematiques.dart'
    show effectifMinimalComparaison;

class PanneauV6Experimental extends StatefulWidget {
  const PanneauV6Experimental({super.key});

  @override
  State<PanneauV6Experimental> createState() => _PanneauV6ExperimentalState();
}

class _PanneauV6ExperimentalState extends State<PanneauV6Experimental> {
  static const Color _card = Color(0xFF111F30);
  static const Color _or = Color(0xFFFFD700);
  static const Color _gris = Colors.white54;

  /// Part des courses sur lesquelles les deux réglages divergent. Modifiable
  /// par l'utilisateur : c'est un paramètre de CALCUL, pas un paramètre d'IA.
  double _partDiscordante = 0.10;

  /// Écart de taux que l'on veut pouvoir démontrer.
  double _delta = 0.02;

  /// Nombre de comparaisons simultanées, pour Bonferroni.
  int _nbComparaisons = 1;

  double get _effectif =>
      effectifMinimalComparaison(partDiscordante: _partDiscordante, delta: _delta);

  /// Niveau corrigé par Bonferroni. `null` si le nombre de comparaisons n'est
  /// pas exploitable — on ne divise pas par zéro ni par un négatif.
  double? get _niveauCorrige {
    if (_nbComparaisons < 1) return null;
    return 0.05 / _nbComparaisons;
  }

  @override
  Widget build(BuildContext context) {
    final double? corrige = _niveauCorrige;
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
              const Text('Mécanisme expérimental V6 — effectif minimal',
                  style: TextStyle(
                      color: _or, fontWeight: FontWeight.bold, fontSize: 15)),
            ],
          ),
          const SizedBox(height: 6),
          const Text(
            'Nombre de courses nécessaires pour qu\'un écart de taux soit '
            'démontrable par comparaison appariée (80 % de puissance, '
            '5 % bilatéral). Ce panneau CALCULE : il ne change aucun poids, '
            'aucun seuil, aucun apprentissage.',
            style: TextStyle(color: _gris, fontSize: 12, height: 1.35),
          ),
          const SizedBox(height: 14),
          _curseur(
            label: 'Part discordante',
            valeur: _partDiscordante,
            min: 0.01,
            max: 0.50,
            pas: 0.01,
            texte: '${(_partDiscordante * 100).toStringAsFixed(0)} %',
            onChanged: (double v) => setState(() => _partDiscordante = v),
          ),
          _curseur(
            label: 'Écart à démontrer',
            valeur: _delta,
            min: 0.005,
            max: 0.10,
            pas: 0.005,
            texte: '${(_delta * 100).toStringAsFixed(1)} points',
            onChanged: (double v) => setState(() => _delta = v),
          ),
          const SizedBox(height: 6),
          Row(
            children: <Widget>[
              const Text('Comparaisons simultanées',
                  style: TextStyle(color: _gris, fontSize: 12)),
              const Spacer(),
              IconButton(
                onPressed: _nbComparaisons > 1
                    ? () => setState(() => _nbComparaisons--)
                    : null,
                icon: const Icon(Icons.remove_circle_outline, size: 20),
                color: _or,
              ),
              Text('$_nbComparaisons',
                  style: const TextStyle(
                      color: Colors.white, fontWeight: FontWeight.bold)),
              IconButton(
                onPressed: () => setState(() => _nbComparaisons++),
                icon: const Icon(Icons.add_circle_outline, size: 20),
                color: _or,
              ),
            ],
          ),
          const Divider(color: Colors.white12, height: 22),
          _ligne('Effectif minimal requis', '${_effectif.ceil()} courses',
              accent: true),
          _ligne('Niveau corrigé (Bonferroni)',
              corrige == null ? 'non calculable' : corrige.toStringAsFixed(5)),
          const SizedBox(height: 10),
          const Text(
            '⚠️ Le niveau corrigé divise 5 % par le nombre RÉEL de comparaisons. '
            'Avec une seule comparaison il vaut 5 % : aucune correction n\'est '
            'inventée là où il n\'y a rien à corriger.',
            style: TextStyle(color: _gris, fontSize: 11, height: 1.3),
          ),
        ],
      ),
    );
  }

  Widget _curseur({
    required String label,
    required double valeur,
    required double min,
    required double max,
    required double pas,
    required String texte,
    required ValueChanged<double> onChanged,
  }) =>
      Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              Text(label,
                  style: const TextStyle(color: _gris, fontSize: 12)),
              const Spacer(),
              Text(texte,
                  style: const TextStyle(
                      color: Colors.white,
                      fontSize: 12,
                      fontWeight: FontWeight.bold)),
            ],
          ),
          Slider(
            value: valeur.clamp(min, max),
            min: min,
            max: max,
            divisions: ((max - min) / pas).round(),
            activeColor: _or,
            onChanged: onChanged,
          ),
        ],
      );

  Widget _ligne(String label, String valeur, {bool accent = false}) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 3),
        child: Row(
          children: <Widget>[
            Expanded(
                child:
                    Text(label, style: const TextStyle(color: _gris, fontSize: 12))),
            Text(valeur,
                style: TextStyle(
                    color: accent ? _or : Colors.white,
                    fontSize: 13,
                    fontWeight: accent ? FontWeight.bold : FontWeight.normal)),
          ],
        ),
      );
}
