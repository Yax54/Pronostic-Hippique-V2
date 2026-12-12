// ═══════════════════════════════════════════════════════════════════════════
//  PROBABILITÉS IMPLICITES DU MARCHÉ — É10 renforcée / NA-19 (PC-08)
//
//  CE QUE CE FICHIER CORRIGE
//  -------------------------
//  Avant, l'application affichait « ~x % de réussite » à partir de `1/cote`.
//  Or la somme des `1/cote` d'une course dépasse 1 : l'excédent est le
//  prélèvement de l'opérateur. Sans renormalisation, CHAQUE probabilité était
//  surestimée. Les paris à plusieurs chevaux utilisaient en outre des facteurs
//  sans source (0,75 ; 0,55 ; ×2,8 ; ×6 ; ×0,30 ; ×0,20), dont ceux du tiercé
//  corrigeaient dans le sens INVERSE du modèle publié.
//
//  CE QUE CE FICHIER FAIT
//  ----------------------
//  1. Renormalisation proportionnelle : p_i = (1/c_i) / Σ_j (1/c_j).
//     Par construction Σ p_i = 1.
//  2. Paris à plusieurs chevaux : modèle de Harville (1973). La probabilité
//     d'un ordre (a, b, c) est p_a × p_b/(1−p_a) × p_c/(1−p_a−p_b) : le cheval
//     déjà classé est retiré du champ, les facteurs sont donc SUPÉRIEURS à 1.
//
//  CE QUE CE FICHIER NE FAIT PAS — LIMITES DÉCLARÉES
//  -------------------------------------------------
//  • Ce sont des probabilités IMPLICITES DES COTES, pas des probabilités
//    étalonnées de l'IA. Aucun score IA n'entre dans ce calcul.
//  • La renormalisation proportionnelle ne corrige PAS le biais
//    favori/outsider (Thaler et Ziemba, 1988) : les outsiders restent
//    surestimés, les favoris sous-estimés.
//  • Harville est une APPROXIMATION : il surestime les chances de place des
//    favoris. Il est utilisé faute de mieux et doit être présenté comme tel.
//  • Les cotes lues avant le départ ne sont pas les rapports définitifs.
//
//  CONDITIONS DE VALIDITÉ — sinon le résultat est `null` (« inconnue »)
//  -------------------------------------------------------------------
//  • au moins deux chevaux dans le champ ;
//  • une cote exploitable (> 1) pour CHAQUE cheval du champ : un champ
//    incomplet donnerait une somme trop faible, donc des probabilités encore
//    surestimées ;
//  • Σ (1/c) ≥ 1 : un marché mutuel à prélèvement positif ne peut pas donner
//    moins. Une somme inférieure prouve que les cotes ne forment pas un marché
//    complet et cohérent.
//  Aucune cote absente n'est remplacée par une valeur de repli.
// ═══════════════════════════════════════════════════════════════════════════

/// Raison pour laquelle le champ ne permet aucune probabilité.
enum MotifChampMarche {
  /// Moins de deux chevaux.
  effectifInsuffisant,

  /// Au moins un cheval du champ n'a pas de cote exploitable.
  champIncomplet,

  /// Σ (1/cote) < 1 : les cotes ne forment pas un marché complet.
  cotesIncoherentes,
}

/// Tolérance sur Σ (1/cote) ≥ 1 : arrondi d'arithmétique flottante seulement.
const double kToleranceSommeInverses = 1e-9;

/// Résultat de la lecture d'un champ : soit un [champ], soit un [motif].
class LectureChampMarche {
  const LectureChampMarche._(this.champ, this.motif);

  final ChampMarche? champ;
  final MotifChampMarche? motif;

  bool get exploitable => champ != null;
}

/// Champ complet d'une course, probabilités renormalisées (Σ = 1).
class ChampMarche {
  ChampMarche._(this._p, this.sommeInverses);

  final Map<String, double> _p;

  /// Σ (1/cote) AVANT renormalisation. Toujours ≥ 1.
  final double sommeInverses;

  /// Part des enjeux redistribuée implicite : 1 / Σ (1/cote).
  double get tauxRetourImplicite => 1.0 / sommeInverses;

  /// Prélèvement implicite : 1 − 1 / Σ (1/cote).
  double get prelevementImplicite => 1.0 - tauxRetourImplicite;

  int get effectif => _p.length;

  Iterable<String> get numeros => _p.keys;

  /// Probabilité implicite que [numero] gagne ; `null` s'il n'est pas du champ.
  double? gagnant(String numero) => _p[numero];

  /// Harville : probabilité que les chevaux arrivent EXACTEMENT dans l'ordre
  /// donné aux premières places. `null` si un numéro est inconnu ou répété.
  double? ordreExact(List<String> ordre) {
    if (!_selectionValide(ordre)) return null;
    if (ordre.length > effectif) return 0.0;
    final places = <String>{};
    var produit = 1.0;
    for (final n in ordre) {
      final reste = _masseRestante(places);
      if (!(reste > 0)) return 0.0;
      produit *= _p[n]! / reste;
      places.add(n);
    }
    return _borne(produit);
  }

  /// Harville : probabilité que TOUS les chevaux de [selection] figurent parmi
  /// les [k] premiers, dans n'importe quel ordre.
  ///
  /// - Simple Placé : un cheval, `k` = 2 ou 3 ;
  /// - Couplé Gagnant : deux chevaux, `k` = 2 ; Couplé Placé : `k` = 3 ;
  /// - Tiercé / Quarté+ / Quinté+ (désordre inclus) : `k` = taille du jeu.
  ///
  /// `null` si un numéro est inconnu ou répété, ou si `k` < 1.
  double? tousDansLesPremiers(List<String> selection, int k) {
    if (k < 1 || !_selectionValide(selection)) return null;
    final kk = k < effectif ? k : effectif;
    final sel = selection.toSet();
    if (sel.length > kk) return 0.0;
    return _borne(_parcours(0, kk, sel, <String>{}, sel.length));
  }

  double _parcours(
    int profondeur,
    int k,
    Set<String> sel,
    Set<String> places,
    int restants,
  ) {
    // Tous les chevaux choisis sont classés : les rangs suivants peuvent être
    // occupés par n'importe qui, leur masse totale vaut 1.
    if (restants == 0) return 1.0;
    final libres = k - profondeur;
    if (libres < restants) return 0.0;
    final reste = _masseRestante(places);
    if (!(reste > 0)) return 0.0;
    var total = 0.0;
    for (final e in _p.entries) {
      if (places.contains(e.key)) continue;
      final choisi = sel.contains(e.key);
      // Un cheval hors sélection ne peut prendre ce rang que s'il reste assez
      // de rangs pour classer tous les chevaux choisis.
      if (!choisi && libres - 1 < restants) continue;
      places.add(e.key);
      total += (e.value / reste) *
          _parcours(profondeur + 1, k, sel, places, restants - (choisi ? 1 : 0));
      places.remove(e.key);
    }
    return total;
  }

  /// Masse des chevaux non encore classés, SOMMÉE (et non 1 − Σ classés) pour
  /// éviter l'annulation numérique quand il ne reste qu'un cheval.
  double _masseRestante(Set<String> places) {
    var s = 0.0;
    for (final e in _p.entries) {
      if (!places.contains(e.key)) s += e.value;
    }
    return s;
  }

  bool _selectionValide(List<String> selection) {
    if (selection.isEmpty) return false;
    if (selection.toSet().length != selection.length) return false;
    return selection.every(_p.containsKey);
  }

  static double _borne(double v) => v < 0.0 ? 0.0 : (v > 1.0 ? 1.0 : v);
}

/// Construit le champ à partir des cotes de TOUS les chevaux qui courent.
///
/// [cotesParNumero] : une entrée par cheval du champ ; `null` signifie « pas de
/// cote ». Les chevaux hors course doivent être retirés par l'appelant.
LectureChampMarche lireChampMarche(Map<String, double?> cotesParNumero) {
  if (cotesParNumero.length < 2) {
    return const LectureChampMarche._(
        null, MotifChampMarche.effectifInsuffisant);
  }
  var somme = 0.0;
  for (final c in cotesParNumero.values) {
    if (c == null || c.isNaN || c.isInfinite || !(c > 1.0)) {
      return const LectureChampMarche._(null, MotifChampMarche.champIncomplet);
    }
    somme += 1.0 / c;
  }
  if (somme < 1.0 - kToleranceSommeInverses) {
    return const LectureChampMarche._(
        null, MotifChampMarche.cotesIncoherentes);
  }
  final p = <String, double>{
    for (final e in cotesParNumero.entries) e.key: (1.0 / e.value!) / somme,
  };
  return LectureChampMarche._(ChampMarche._(p, somme), null);
}

/// Nombre de places payées au Simple Placé selon le nombre de chevaux inscrits.
///
/// Règlement des paris (l. 1270-1273) : premier et deuxième dans les courses de
/// moins de huit chevaux inscrits ; premier, deuxième et troisième à partir de
/// huit.
int placesPayeesSimplePlace(int nbInscrits) => nbInscrits >= 8 ? 3 : 2;

/// Libellé d'une probabilité implicite, donnée en FRACTION (0 à 1).
///
/// `null` → « probabilité inconnue ». Sous 1 %, « < 1 % » : un arrondi à
/// « 0 % » dirait à tort que l'événement est impossible.
String libelleProbabiliteMarche(double? fraction) {
  if (fraction == null || fraction.isNaN || fraction < 0 || fraction > 1) {
    return 'probabilité inconnue';
  }
  final pct = fraction * 100.0;
  if (pct < 1.0) return 'marché < 1 %';
  if (pct < 10.0) {
    return 'marché ≈ ${pct.toStringAsFixed(1).replaceAll('.', ',')} %';
  }
  return 'marché ≈ ${pct.toStringAsFixed(0)} %';
}

/// Mention à afficher près de toute probabilité issue de ce fichier.
const String kMentionProbabilitesMarche =
    'Probabilités implicites des cotes du champ (prélèvement retiré par '
    'renormalisation ; paris à plusieurs chevaux : modèle de Harville, une '
    'approximation). Ce ne sont pas des probabilités étalonnées de l\'IA.';
