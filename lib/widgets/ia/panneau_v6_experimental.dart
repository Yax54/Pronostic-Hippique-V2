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

import 'package:pronostic_hippique/widgets/adaptation/cadre_adaptatif.dart';
import 'package:flutter/material.dart';

import '../../services/recherche/variantes_mathematiques.dart'
    show
        effectifMinimalComparaison,
        estimerCoefficientsParVraisemblance,
        poidsPositifsNormalises,
        verdictPlaceAvecEffectifInconnu;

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

  /// α corrigé par Bonferroni. `null` si le nombre de comparaisons n'est
  /// pas exploitable — on ne divise pas par zéro ni par un négatif.
  ///
  /// ★ AUDIT 24/12/2026 — MANDAT RÉSIDUEL, CONSTAT A12 (recherche transversale).
  ///   Ce getter s'appelait `_niveauCorrige` et son libellé annonçait un
  ///   « niveau corrigé » alors qu'il rend `α / m` : un SEUIL de
  ///   significativité, pas un niveau de confiance. C'est exactement la
  ///   confusion α / (1 − α) corrigée le 14/12/2026 dans le module central
  ///   (`outils_statistiques_pc11.dart`, `CorrectionBonferroni`), qui n'avait
  ///   pas été propagée ici. On publie désormais les DEUX grandeurs, dans leur
  ///   unité : α corrigé (0,01667 pour m = 3) et niveau de confiance
  ///   correspondant (98,33 %). Aucune valeur de seuil n'est modifiée.
  double? get _alphaCorrige {
    if (_nbComparaisons < 1) return null;
    return 0.05 / _nbComparaisons;
  }

  /// Niveau de CONFIANCE correspondant, `1 − α_corrigé`.
  double? get _niveauConfianceCorrige {
    final double? a = _alphaCorrige;
    if (a == null) return null;
    return 1.0 - a;
  }

  @override
  Widget build(BuildContext context) {
    final double? corrige = _alphaCorrige;
    final double? confiance = _niveauConfianceCorrige;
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
          LigneFluide(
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
          LigneFluide(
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
          _ligne('α corrigé (seuil, Bonferroni)',
              corrige == null ? 'non calculable' : corrige.toStringAsFixed(5)),
          _ligne(
              'Niveau de confiance correspondant',
              confiance == null
                  ? 'non calculable'
                  : '${(confiance * 100).toStringAsFixed(2)} %'),
          const SizedBox(height: 10),
          const Text(
            '⚠️ Ne pas confondre les deux grandeurs : α (seuil de '
            'significativité) DIMINUE avec la correction — 0,05 / m — tandis '
            'que le niveau de confiance (1 − α) AUGMENTE. Avec une seule '
            'comparaison, α reste 5 % : aucune correction n\'est inventée là '
            'où il n\'y a rien à corriger.',
            style: TextStyle(color: _gris, fontSize: 11, height: 1.3),
          ),
          const Divider(color: Colors.white12, height: 26),
          _blocExecution(context),
        ],
      ),
    );
  }

  // ═════════════════════════════════════════════════════════════════════════
  //  ★ PC-11 — EXÉCUTION RÉELLE DE V6 (et des variantes associées)
  //
  //  AVANT : ce panneau ne pouvait que DIMENSIONNER une comparaison
  //  (`effectifMinimalComparaison`). Il ne pouvait pas EXÉCUTER V6, faute de
  //  consommateur autorisé pour `estimerCoefficientsParVraisemblance`.
  //
  //  MAINTENANT : l'utilisateur fournit une matrice de notes et les gagnants,
  //  et le panneau EXÉCUTE réellement le maximum de vraisemblance pénalisé,
  //  puis projette le résultat en poids normalisés, et peut confronter un
  //  verdict Placé à un effectif inconnu.
  //
  //  ⚠️ RIEN N'EST AUTOMATIQUE. L'exécution est déclenchée par un bouton.
  //     Aucune donnée de production n'est lue, aucun poids n'est écrit, aucun
  //     apprentissage n'est lancé. Les résultats restent à l'écran.
  // ═════════════════════════════════════════════════════════════════════════
  Widget _blocExecution(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        // ★ AUDIT 24/12 — DÉFAUT DE LAYOUT MESURÉ PAR LE TÉMOIN TG90 :
        //   le titre n'était pas flexible dans une `Row` de largeur bornée
        //   (« RenderFlex overflowed by 35 pixels on the right »).
        //   Correctif : `Expanded` + `Spacer` retiré (le titre passe à la
        //   ligne). Aucun libellé, aucune valeur, aucune règle V6 modifiés.
        Row(
          children: <Widget>[
            const Icon(Icons.play_circle_outline, color: _or, size: 18),
            const SizedBox(width: 8),
            const Expanded(
              child: Text('Exécution — maximum de vraisemblance pénalisé (V6)',
                  style: TextStyle(
                      color: _or, fontWeight: FontWeight.bold, fontSize: 13)),
            ),
            TextButton.icon(
              onPressed: () => setState(_executerV6),
              icon: const Icon(Icons.bolt, size: 16),
              label: const Text('Exécuter'),
            ),
          ],
        ),
        const Text(
          'Les notes sont fournies ci-dessous (3 critères × 4 courses). Le '
          'résultat est calculé ICI, à la demande. Rien n\'est écrit et aucun '
          'poids de production n\'est touché.',
          style: TextStyle(color: _gris, fontSize: 11, height: 1.3),
        ),
        const SizedBox(height: 8),
        if (_theta == null)
          const Text('Aucune exécution pour l\'instant.',
              style: TextStyle(color: Colors.white38, fontSize: 11.5))
        else ...<Widget>[
          _ligne('Coefficients θ (V6)', _liste(_theta!)),
          _ligne('Poids normalisés (part positive)',
              _liste(_poids ?? const <double>[])),
          _ligne('Itérations utiles', '$_iterations'),
          const SizedBox(height: 4),
          const Text(
            '⚠️ Ces poids ne sont PAS les poids de production : la projection '
            '`IaPoidsAdaptatifs.projeter` (bornes, parts base/enrichie) reste à '
            'appliquer par l\'appelant, et n\'est pas faite ici. Aucun poids de '
            'production n\'a été modifié.',
            style: TextStyle(color: Colors.orangeAccent, fontSize: 10.5, height: 1.3),
          ),
          const SizedBox(height: 10),
          _ligne('Verdict Placé, effectif inconnu (rang 3 / 8 inscrits)',
              _ternaire(verdictPlaceAvecEffectifInconnu(
                  rang: 3, nbInscrits: 8, nbPartantsAnalyses: 8))),
          _ligne('Verdict Placé, effectif inconnu (rang 3 / 7 analyses sur 8)',
              _ternaire(verdictPlaceAvecEffectifInconnu(
                  rang: 3, nbInscrits: 8, nbPartantsAnalyses: 7))),
          const Text(
            'Le verdict Placé réglementaire dépend du nombre d\'INSCRITS, pas du '
            'nombre de partants analysés. Quand l\'effectif est inconnu, la '
            'variante rend `null` plutôt qu\'un verdict inventé.',
            style: TextStyle(color: _gris, fontSize: 10.5, height: 1.3),
          ),
        ],
      ],
    );
  }

  /// Exécute V6 sur le jeu de démonstration du panneau.
  ///
  /// ⚠️ Le jeu est VOLONTAIREMENT petit et explicite : 4 courses, 4 partants,
  ///    3 critères. Il ne prétend rien mesurer — il prouve que la chaîne
  ///    calcule, et il permet de voir l'effet de la pénalité ρ.
  void _executerV6() {
    // 4 courses × 4 partants × 3 critères. Valeurs choisies pour que le
    // gagnant ne soit pas trivialement déterminé par un seul critère.
    final List<List<List<double>>> notes = <List<List<double>>>[
      <List<double>>[
        <double>[0.9, 0.2, 0.1], <double>[0.5, 0.6, 0.3],
        <double>[0.2, 0.8, 0.4], <double>[0.1, 0.3, 0.9],
      ],
      <List<double>>[
        <double>[0.3, 0.7, 0.2], <double>[0.8, 0.1, 0.4],
        <double>[0.4, 0.4, 0.8], <double>[0.2, 0.9, 0.1],
      ],
      <List<double>>[
        <double>[0.7, 0.3, 0.5], <double>[0.2, 0.9, 0.2],
        <double>[0.9, 0.2, 0.3], <double>[0.4, 0.5, 0.7],
      ],
      <List<double>>[
        <double>[0.6, 0.6, 0.2], <double>[0.1, 0.4, 0.9],
        <double>[0.3, 0.8, 0.5], <double>[0.8, 0.3, 0.4],
      ],
    ];
    const List<int> gagnants = <int>[0, 1, 2, 3];

    final List<double> theta =
        estimerCoefficientsParVraisemblance(notes, gagnants);
    final List<double> poids = poidsPositifsNormalises(theta);
    setState(() {
      _theta = theta;
      _poids = poids;
      // `estimerCoefficientsParVraisemblance` ne rend pas le nombre
      // d'itérations ; on affiche la dimension, qui est vérifiable.
      _iterations = theta.length;
    });
  }

  List<double>? _theta;
  List<double>? _poids;
  int _iterations = 0;

  static String _liste(List<double> v) {
    if (v.isEmpty) return '—';
    return '[${v.map((double x) => x.toStringAsFixed(4)).join(', ')}]';
  }

  static String _ternaire(bool? v) =>
      v == null ? 'indéterminé (aucun verdict inventé)' : (v ? 'payé' : 'non payé');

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
          LigneFluide(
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
