// ══════════════════════════════════════════════════════════════════════════════
//  diagnostic_v6.dart — Diagnostic STRUCTURÉ par critère de l'estimateur V6
//
//  POURQUOI CE FICHIER EXISTE (chantier de clôture BLOC 1, arbitrage validé) :
//    L'ancien diagnostic `_genererDiagnosticGlobal` publiait une CHAÎNE de
//    texte ( « 🟢 Forme récente : 62.4% (+3.1%) » ) que les tests d'audit
//    devaient découper par EXPRESSION RÉGULIÈRE sur des libellés d'affichage.
//    C'est une dépendance de test à la mise en forme, et elle est fragile :
//    changer un libellé casse silencieusement la mesure.
//
//    Ce fichier remplace cela par des DONNÉES STRUCTURÉES : un objet par
//    critère, sérialisable, directement lisible par les tests et par les
//    outils du BLOC 2 (Laboratoire IA, Statistiques IA, IA interactive,
//    diagnostics, suivi de l'apprentissage). Aucun stockage nouveau : ces
//    objets voyagent DANS `JournalEntree`, qui existe déjà.
//
//  SOURCE UNIQUE : `IaMemoryService._apprendreV6` construit ces objets à
//    partir de `ResultatV6` (theta, ecartType, z, poidsPositifs) et de
//    l'état des poids AVANT puis APRÈS projection. Aucune valeur n'est
//    inventée ici : toute grandeur est soit lue, soit explicitement
//    déclarée indéterminée avec son motif.
// ══════════════════════════════════════════════════════════════════════════════

/// Motif pour lequel une grandeur d'un critère n'est pas calculable.
///
/// ⚠️ Ce n'est JAMAIS « 0 » : une grandeur non calculable n'est pas nulle,
/// elle est INDÉTERMINÉE. Confondre les deux était un défaut de l'ancien
/// diagnostic (un critère constant recevait `z = 0`, ce qui se lisait comme
/// « coefficient non significatif » alors que la vérité est « variance
/// infinie, donc z n'existe pas »).
enum MotifIndetermination {
  /// Aucun motif : toutes les grandeurs sont calculables.
  aucun,

  /// Le critère est CONSTANT sur 100 % des partants du corpus d'estimation.
  /// Conséquence mathématique : la dérivée seconde de la log-vraisemblance
  /// par rapport à son coefficient est identiquement nulle, donc
  /// l'information de Fisher est nulle, donc la variance est INFINIE et
  /// l'écart-type aussi. `z = θ/σ` n'existe pas.
  critereConstant,

  /// La matrice d'information n'a pas pu être inversée sur la diagonale de ce
  /// critère (variance non finie ou numériquement nulle). L'écart-type est
  /// déclaré infini, `z` indéterminé.
  varianceNonFinie,

  /// Le critère n'a pas été trouvé dans la liste ordonnée des 19 critères.
  /// Signale une incohérence d'appariement, jamais une valeur par défaut.
  critereInconnu,
}

/// Diagnostic d'UN critère après une estimation V6.
///
/// Toutes les grandeurs sont dans l'échelle du modèle : `theta` porte sur
/// `x = note / 10` (donc une note de 0 à 100 donne un `x` de 0 à 10), et les
/// poids sont des FRACTIONS de somme 1 (`0.052 = 5.2 %`).
class DiagnosticCritereV6 {
  /// Identifiant machine du critère (`forme`, `cote`, `elo`, …), membre de
  /// `IaPoidsAdaptatifs.kClesOrdonnees`.
  final String critere;

  /// Position du critère dans `kClesOrdonnnees` (0 à 18). Sert de garde
  /// d'appariement : si l'ordre change, la position le révèle.
  final int position;

  /// Coefficient estimé θ, dans l'échelle `x = note / 10`.
  final double theta;

  /// Écart-type σ de θ.
  ///
  /// DÉFINITION EXACTE : σ_j = sqrt( [ I(θ̂)⁻¹ ]_jj ), où `I(θ̂)` est la
  /// matrice d'information OBSERVÉE, c'est-à-dire la Hessienne de la
  /// log-vraisemblance conditionnelle SANS le terme de pénalisation :
  ///   I(θ)_kl = Σ_courses Σ_partants p_i ( δ_kl x_ik x_il − x_ik x_il )
  ///           + Σ_courses ( Σ_i p_i x_ik )( Σ_j p_j x_jl )
  /// autrement dit `Σ_i p_i x_ik x_il − (Σ_i p_i x_ik)(Σ_i p_i x_il)`,
  /// sommée sur les courses, `p` étant les probabilités Softmax du modèle.
  /// (Voir `v6_estimateur.dart`, `_derivees` → `hessienneSansPenalisation`.)
  ///
  /// ⚠️ `double.infinity` signifie « variance infinie », pas « très grand » :
  /// c'est le cas d'un critère constant (voir [motif]).
  final double ecartType;

  /// Statistique de Wald `z = θ / σ`. `null` — JAMAIS 0 — quand σ est infini.
  final double? z;

  /// Poids du critère AVANT cette estimation, avant projection (fraction).
  final double poidsAvant;

  /// Poids APRÈS estimation ET projection (fraction). C'est la valeur
  /// effectivement écrite et utilisée par le moteur de scoring.
  final double poidsApres;

  /// `poidsApres − poidsAvant`.
  final double variation;

  /// `true` si la projection a ramené ce poids sur une de ses bornes
  /// (`IaPoidsAdaptatifs.bornesIndividuelles()`), c'est-à-dire si la valeur
  /// écrite est contrainte et non libre.
  final bool sature;

  /// Motif d'indétermination le cas échéant.
  final MotifIndetermination motif;

  /// Part de la variation attribuable à la PROJECTION plutôt qu'à
  /// l'estimation. `poidsApres − poidsProjeteLibre`.
  ///
  /// Utile au Laboratoire : une variation forte peut venir de l'estimation
  /// (information nouvelle) ou de la projection (contrainte de somme et de
  /// bornes). Confondre les deux fait attribuer à θ un effet qu'il n'a pas.
  final double effetProjection;

  const DiagnosticCritereV6({
    required this.critere,
    required this.position,
    required this.theta,
    required this.ecartType,
    required this.z,
    required this.poidsAvant,
    required this.poidsApres,
    required this.effetProjection,
    this.sature = false,
    this.motif = MotifIndetermination.aucun,
  }) : variation = poidsApres - poidsAvant;

  /// `true` si θ est estimable (σ fini).
  bool get estimable => ecartType.isFinite;

  /// `true` si le coefficient est significativement non nul à 5 %
  /// (|z| > 1,96). Toujours `false` si non estimable.
  bool get significatif5 => z != null && z!.abs() > 1.96;

  Map<String, dynamic> toJson() => <String, dynamic>{
        'c': critere,
        'p': position,
        't': theta,
        // σ infini n'est pas représentable en JSON : on publie `null` et le
        // motif porte l'information. `-1` serait une valeur inventée.
        's': ecartType.isFinite ? ecartType : null,
        'z': z,
        'pa': poidsAvant,
        'pb': poidsApres,
        'd': variation,
        'ep': effetProjection,
        'sat': sature,
        'm': motif.name,
      };

  factory DiagnosticCritereV6.fromJson(Map<String, dynamic> j) {
    final MotifIndetermination motif = MotifIndetermination.values.firstWhere(
      (MotifIndetermination m) => m.name == (j['m'] as String? ?? 'aucun'),
      orElse: () => MotifIndetermination.aucun,
    );
    final num? s = j['s'] as num?;
    return DiagnosticCritereV6(
      critere: j['c'] as String,
      position: j['p'] as int,
      theta: (j['t'] as num).toDouble(),
      // Absence de σ ⇒ indéterminé, donc infini. On ne comble PAS par 0.
      ecartType: s == null ? double.infinity : s.toDouble(),
      z: (j['z'] as num?)?.toDouble(),
      poidsAvant: (j['pa'] as num).toDouble(),
      poidsApres: (j['pb'] as num).toDouble(),
      effetProjection: (j['ep'] as num?)?.toDouble() ?? 0.0,
      sature: j['sat'] as bool? ?? false,
      motif: motif,
    );
  }

  @override
  String toString() =>
      'DiagnosticCritereV6($critere #$position, θ=${theta.toStringAsFixed(6)}, '
      'σ=${ecartType.isFinite ? ecartType.toStringAsFixed(6) : '∞'}, '
      'z=${z == null ? 'n.d.' : z!.toStringAsFixed(2)}, '
      '${(poidsAvant * 100).toStringAsFixed(2)}%→'
      '${(poidsApres * 100).toStringAsFixed(2)}%, '
      'motif=${motif.name}${sature ? ', saturé' : ''})';
}

/// Diagnostic complet d'une estimation V6 : un objet par critère + le contexte
/// de l'estimation.
class DiagnosticV6 {
  /// Diagnostic des 19 critères, dans l'ordre de `kClesOrdonnees`.
  final List<DiagnosticCritereV6> criteres;

  /// Nombre de courses du corpus d'estimation.
  final int nbCourses;

  /// Nombre de partants du corpus.
  final int nbPartants;

  /// Itérations de Newton réellement effectuées.
  final int iterations;

  /// `true` si le critère d'arrêt a été atteint (gradient sous la tolérance).
  final bool converge;

  /// Valeur de la pénalisation ρ utilisée.
  final double penalisation;

  /// Échelle appliquée aux notes (`x = note / echelle`).
  final double echelle;

  const DiagnosticV6({
    required this.criteres,
    required this.nbCourses,
    required this.nbPartants,
    required this.iterations,
    required this.converge,
    required this.penalisation,
    required this.echelle,
  });

  /// Critères non estimables (σ infini).
  List<DiagnosticCritereV6> get nonEstimables => criteres
      .where((DiagnosticCritereV6 c) => !c.estimable)
      .toList(growable: false);

  /// Critères dont le poids a été ramené sur une borne par la projection.
  List<DiagnosticCritereV6> get satures =>
      criteres.where((DiagnosticCritereV6 c) => c.sature).toList(growable: false);

  /// Somme des poids après projection. Contrôle d'intégrité : doit valoir 1
  /// à 1e-9 près.
  double get sommePoidsApres => criteres.fold<double>(
      0.0, (double a, DiagnosticCritereV6 c) => a + c.poidsApres);

  /// Accès par identifiant de critère ; `null` si absent.
  DiagnosticCritereV6? parCritere(String cle) {
    for (final DiagnosticCritereV6 c in criteres) {
      if (c.critere == cle) return c;
    }
    return null;
  }

  /// Table `critère → grandeur nommée`, pour les tests qui mesurent une
  /// grandeur précise sur les 19 critères.
  ///
  /// `champ` ∈ {'theta', 'ecartType', 'poidsAvant', 'poidsApres',
  /// 'variation', 'effetProjection'}. Toute autre valeur lève, plutôt que de
  /// renvoyer une table vide qui ferait passer un test par vacuité.
  Map<String, double> critereParClePourTest(String champ) {
    double valeur(DiagnosticCritereV6 c) {
      switch (champ) {
        case 'theta':
          return c.theta;
        case 'ecartType':
          return c.ecartType;
        case 'poidsAvant':
          return c.poidsAvant;
        case 'poidsApres':
          return c.poidsApres;
        case 'variation':
          return c.variation;
        case 'effetProjection':
          return c.effetProjection;
        default:
          throw ArgumentError.value(
              champ, 'champ', 'grandeur inconnue du diagnostic V6');
      }
    }

    return <String, double>{
      for (final DiagnosticCritereV6 c in criteres) c.critere: valeur(c),
    };
  }

  /// Accès par position ; `null` hors bornes.
  DiagnosticCritereV6? parPosition(int p) {
    if (p < 0 || p >= criteres.length) return null;
    return criteres[p];
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
        'criteres': criteres.map((DiagnosticCritereV6 c) => c.toJson()).toList(),
        'nbCourses': nbCourses,
        'nbPartants': nbPartants,
        'iterations': iterations,
        'converge': converge,
        'rho': penalisation,
        'echelle': echelle,
      };

  factory DiagnosticV6.fromJson(Map<String, dynamic> j) => DiagnosticV6(
        criteres: (j['criteres'] as List<dynamic>)
            .map((dynamic e) =>
                DiagnosticCritereV6.fromJson(e as Map<String, dynamic>))
            .toList(),
        nbCourses: j['nbCourses'] as int,
        nbPartants: j['nbPartants'] as int,
        iterations: j['iterations'] as int,
        converge: j['converge'] as bool,
        penalisation: (j['rho'] as num).toDouble(),
        echelle: (j['echelle'] as num).toDouble(),
      );

  /// Rendu TEXTILE de repli pour l'affichage : ne sert JAMAIS de source aux
  /// tests ni aux outils, qui lisent les champs structurés.
  String get resume {
    final StringBuffer b = StringBuffer();
    b.write('V6 — logit conditionnel pénalisé (ρ = $penalisation)\n');
    b.write('courses $nbCourses / partants $nbPartants / '
        'itérations $iterations / convergence $converge\n');
    b.write(criteres
        .map((DiagnosticCritereV6 c) =>
            '${c.critere} θ=${c.theta.toStringAsFixed(6)} '
            '${c.estimable ? 'σ=${c.ecartType.toStringAsFixed(6)}' : 'σ=∞'} '
            '${c.z == null ? 'z n.d.' : 'z=${c.z!.toStringAsFixed(2)}'} '
            '${(c.poidsApres * 100).toStringAsFixed(2)} %'
            '${c.sature ? ' [borné]' : ''}'
            '${c.motif != MotifIndetermination.aucun ? ' (${c.motif.name})' : ''}')
        .join('\n'));
    return b.toString();
  }
}
