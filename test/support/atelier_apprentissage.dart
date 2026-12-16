// ═══════════════════════════════════════════════════════════════════════════
//  ATELIER D'APPRENTISSAGE — OUTIL DE CONTRÔLE DE V6
//
//  RÉÉCRITURE DU 15/12/2026 (chantier 56, lot 2/2). CE FICHIER A CHANGÉ DE
//  NATURE : il ne décrit plus l'ancien moteur à gradient, il contrôle V6.
//
//  CE QUI A ÉTÉ SUPPRIMÉ, ET POURQUOI (mesuré, pas supposé)
//  ────────────────────────────────────────────────────────
//  La version précédente contenait des éléments qui décrivaient un moteur
//  DÉSORMAIS INEXISTANT en production :
//
//    • `lrGlobal()` recalculait `0.08 × lrFactor × stabilisation × 1.0`, la
//      formule du pas de gradient. Or `_apprendreParGradient` a été SUPPRIMÉE
//      (ia_memory_service.dart:5100 : « ont été SUPPRIMÉS après validation de
//      V6 »). Le taux d'apprentissage n'existe plus : V6 résout
//      θ̂ = argmax Σ_courses[θ·x_g − ln Σ_j exp(θ·x_j)] − ½ρ‖θ‖² par Newton.
//      Aucun pas, donc aucun taux.
//    • `kFacteur` recopiait le `switch` 1,0/0,5/0,4/0,3 des coefficients par
//      critère. Ce switch n'existe plus : V6 n'a pas de coefficient
//      multiplicatif par critère.
//    • `momentum`, `gelesSuspects`, `gelesAttendus`, `pairesAuSeuilDeGel` et
//      `criteresGeles` décrivaient le GEL DES COEFFICIENTS par corrélation
//      (r ≥ 0,85). MESURE par recherche exhaustive sur ia_memory_service.dart :
//      la chaîne de gel n'existe PLUS. Le seul vestige est
//      `_detecterCorrelationsCriteres` (l.5168), conservé comme DIAGNOSTIC
//      lisible par IA Stats ; il n'influence plus aucun coefficient. La raison
//      est structurelle et documentée l.5113 : « ρ = 1e-2 rend la Hessienne
//      strictement définie positive, donc l'optimum unique même quand deux
//      critères sont parfaitement corrélés ». Un gel n'a plus d'objet.
//    • `propose_` / `decomposerCycle` bâtissaient une décomposition
//      « normalisation + signal » où le « signal » était un incrément de
//      gradient comparé à un choc de renormalisation. Sous V6, la table écrite
//      est une table COMPLÈTE recalculée : parler d'« incrément proposé »
//      n'a plus de sens. La décomposition utile est celle que V6 publie
//      lui-même : `effetProjection = poidsApres − poidsProjeteLibre`.
//    • `journalEstProjete` et `desequilibrePropose` contrôlaient la fidélité
//      d'une RECONSTRUCTION de l'état d'avant projection. V6 publie cet état
//      directement (`DiagnosticCritereV6.poidsAvant`, `.poidsApres`,
//      `.effetProjection`) : il n'y a plus rien à reconstruire, donc plus rien
//      à valider par reconstruction.
//
//  CE QUE CE FICHIER EST MAINTENANT
//  ────────────────────────────────
//  Un outil de trois choses, exclusivement :
//
//    1. SEMER un état de téléphone crédible et le RELIRE par le chemin réel
//       (`recharger()` → `_load()` → `fromJson`), avec garde anti-faux-négatif.
//    2. EXÉCUTER un cycle réel (`enregistrerResultat()`, méthode de production)
//       et en extraire le `DiagnosticV6` publié.
//    3. LIRE les grandeurs authentiquement produites par V6 : θ, σ, z, poids
//       avant/après, variation, saturation, motif d'indétermination, effet de
//       projection. Aucune de ces valeurs n'est recalculée ici.
//
//  ⚠️ ABSENCE LÉGITIME D'APPRENTISSAGE vs DÉFAUT DE RACCORDEMENT
//  ──────────────────────────────────────────────────────────────
//  `_apprendreV6` sort SANS ÉCRIRE de diagnostic dans deux cas légitimes :
//    • moins de 3 courses exploitables (`historique.length < 3`, l.4875) ;
//    • moins de 3 courses avec gagnant identifié (`notes.length < 3`, l.4914).
//  Dans ces cas `dernierDiagnosticV6` peut encore porter l'estimation d'un
//  cycle ANTÉRIEUR — une valeur PÉRIMÉE, pas une valeur courante.
//  L'atelier ne peut donc pas se contenter de lire `dernierDiagnosticV6` : il
//  doit distinguer les deux situations. C'est le rôle de [issueCycle] :
//      • `IssueCycle.legitime` — aucune entrée de journal V6 écrite : le
//        moteur n'a rien estimé, et c'est CORRECT ;
//      • `IssueCycle.raccordement` — une entrée V6 a été écrite mais elle ne
//        porte pas de diagnostic structuré : DÉFAUT de raccordement, à
//        signaler comme tel et jamais à confondre avec une absence d'appris ;
//      • `IssueCycle.appris` — une entrée V6 avec diagnostic complet.
//
//  ⚠️ AUCUNE FORMULE N'EST ÉCRITE ICI. Le fichier sème une DONNÉE d'entrée
//     (notes 0-100, dates, arrivées — exactement ce qu'un téléphone reçoit),
//     appelle des méthodes PUBLIQUES de production, et lit des champs PUBLICS.
//     Toute grandeur publiée par V6 est lue ; toute grandeur non calculable est
//     déclarée indéterminée avec son motif, jamais remplacée par 0.
//
//  ⚠️ PROTECTIONS RESPÉRÉES : aucun poids initial, aucune borne, aucun seuil,
//     aucune formule de critère, aucune contrainte collective n'est touché ici.
// ═══════════════════════════════════════════════════════════════════════════

import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:pronostic_hippique/services/diagnostic_v6.dart';
import 'package:pronostic_hippique/services/ia_memory_models.dart';
import 'package:pronostic_hippique/services/ia_memory_service.dart';

// ─── Référentiel : les 19 critères, lus dans la PRODUCTION ──────────────────
//
// ⚠️ Ces listes ne recopient RIEN : elles DÉRIVENT de `kClesOrdonnees`,
//    `kClesBase` et `kClesEnrichies`, déclarées par la production elle-même.
//    Une divergence entre l'ordre du modèle et l'ordre attendu par un test
//    serait ainsi impossible à masquer (un test qui recopie l'ordre ne peut
//    pas détecter un changement d'ordre).
final List<String> kCles = List<String>.unmodifiable(
    IaPoidsAdaptatifs.kClesOrdonnees);
final List<String> kBase = List<String>.unmodifiable(IaPoidsAdaptatifs.kClesBase);
final List<String> kEnrichis =
    List<String>.unmodifiable(IaPoidsAdaptatifs.kClesEnrichies);

/// Poids INITIAUX de production, lus dans `IaPoidsAdaptatifs.defaut()`.
///
/// Σ = 1,26 mesuré : ce n'est PAS un défaut de calcul mais la somme BRUTE des
/// dix-neuf littéraux du constructeur, avant toute projection. La valeur n'est
/// pas recopiée : elle est lue, donc si le constructeur change, la mesure suit.
Map<String, double> poidsInitiaux() {
  final p = IaPoidsAdaptatifs.defaut();
  return <String, double>{for (final String k in kCles) k: p.getPoids(k)};
}

const String kDisc = 'Trot Attelé';
const String kPoidsKey = 'ia_poids_v3'; // = IaMemoryService._poidsKey

// ─── Utilitaires numériques ────────────────────────────────────────────────
double sommeSur(Iterable<double> v) => v.fold(0.0, (a, b) => a + b);
double sommeCle(Map<String, double> m, List<String> ks) =>
    ks.fold(0.0, (a, k) => a + (m[k] ?? 0.0));
String f12(double v) => v.toStringAsFixed(12);

String fmtDate(DateTime d) => '${d.day.toString().padLeft(2, '0')}'
    '${d.month.toString().padLeft(2, '0')}'
    '${d.year}';

/// Lit les 19 poids EFFECTIFS du service — chemin de production (`getPoids`).
Map<String, double> poidsEffectifs() => <String, double>{
      for (final k in kCles) k: IaMemoryService.instance.poids.getPoids(k),
    };

/// Écart max, clé la plus décalée, nombre de critères ayant bougé.
(double, String, int) ecart(Map<String, double> a, Map<String, double> b,
    {double seuil = 1e-12}) {
  var maxi = 0.0;
  var pire = '';
  var bouges = 0;
  for (final k in kCles) {
    final d = ((a[k] ?? 0) - (b[k] ?? 0)).abs();
    if (d > seuil) bouges++;
    if (d > maxi) {
      maxi = d;
      pire = k;
    }
  }
  return (maxi, pire, bouges);
}

// ─────────────────── Pronostic de PRODUCTION (sérialisé réel) ───────────────

/// Fabrique un pronostic de production.
///
/// [scoresCriteres] permet de CONTRÔLER la pertinence d'un critère sans toucher
/// au moteur : c'est la donnée d'entrée (les notes 0-100), pas l'algorithme.
/// C'est exactement ce que fait la réalité quand un critère est mieux ou moins
/// bien renseigné. Le moteur, lui, n'est pas modifié.
IaPronostic pronostic({
  required String courseKey,
  required DateTime date,
  bool resolu = true,
  String discipline = kDisc,
  int nbPartants = 5,
  Map<String, ScoresCriteres>? scoresCriteres,
  List<int>? arrivee,
  double variance = 12.0,
}) {
  final arriveeFinale =
      arrivee ?? <int>[for (var n = 1; n <= nbPartants; n++) n];
  return IaPronostic(
    courseKey: courseKey,
    nomCourse: 'PRIX $courseKey',
    hippodrome: 'VINCENNES',
    discipline: discipline,
    datePronostic: date,
    scoresIA: <String, double>{
      for (var n = 1; n <= nbPartants; n++) '$n': 100.0 - (n - 1) * 8.0,
    },
    scoresCriteres: scoresCriteres ??
        <String, ScoresCriteres>{
          for (var n = 1; n <= nbPartants; n++)
            '$n': ScoresCriteres(
              forme: 92.0 - n * 4,
              gains: 82.0 - n * 3,
              record: 72.0 - n * 2,
              cote: 86.0 - n * 5,
              constance: 76.0 - n,
              victoires: 66.0 + n,
              discipline: 61.0 + n * 2,
              distSpec: 89.0 - n * 6,
              jockey: 73.0 - n,
              repos: 56.0 + n,
              hippo: 69.0 - n * 2,
              entraineur: 63.0 + n,
              elo: 79.0 - n * 3,
              terrain: 71.0 + n,
              divergence: 51.0 + n * 4,
              poidsRel: 67.0 - n,
              progression: 75.0 + n * 2,
              mouvCote: 59.0 + n * 3,
              placeDepart: 65.0 - n * 2,
            ),
        },
    varianceScores: variance,
    confiancePredite: 70.0,
    typePariConseille: 'Simple Gagnant',
    favoriIaNom: 'CHEVAL_1',
    arriveeReelle: resolu ? arriveeFinale : null,
    dateResultat: resolu ? date.add(const Duration(hours: 2)) : null,
    resultatsReels: resolu,
    scorePerformance: resolu ? 50.0 : null,
  );
}

/// Historique de [n] courses RÉSOLUES, réparties dans la fenêtre de V6.
///
/// ⚠️ MESURÉ : V6 fenêtre sur `_maxPronosticsAge = 90` jours et retient au plus
///    `_maxPronostics = 600` courses. Les dates doivent rester DANS ces bornes,
///    sinon les courses sont purgées et le corpus est plus petit qu'annoncé —
///    ce qui transformerait un « aucun apprentissage » en artefact de montage.
///    Le décalage de départ est un paramètre pour que deux montages puissent
///    porter sur les mêmes dates sans se recouvrir par accident.
List<IaPronostic> historique({
  int n = 15,
  int joursAvant = 40,
  String discipline = kDisc,
  ScoresCriteres Function(int numero, int courseIndex)? notes,
  List<int> Function(int courseIndex)? arrivee,
}) {
  final base = DateTime.now().subtract(Duration(days: joursAvant));
  return <IaPronostic>[
    for (var i = 0; i < n; i++)
      pronostic(
        courseKey: 'H${1 + i % 3}C${1 + i % 7}_'
            '${fmtDate(base.add(Duration(days: i)))}',
        date: base.add(Duration(days: i)),
        discipline: discipline,
        scoresCriteres: notes == null
            ? null
            : <String, ScoresCriteres>{
                for (var num = 1; num <= 5; num++) '$num': notes(num, i),
              },
        arrivee: arrivee == null ? null : arrivee(i),
      ),
  ];
}

// ─────────────────────────── Graine = état téléphone ───────────────────────

/// Écrit sur le stockage simulé EXACTEMENT ce qu'écrit un téléphone, puis
/// recharge par le chemin réel (`recharger()` → `_load()` → `fromJson`).
///
/// GARDE ANTI-FAUX-NÉGATIF : on vérifie que la graine est réellement chargée.
/// Sans ce contrôle, un `_load()` en erreur laisserait une mémoire vide et
/// toutes les mesures « aucun apprentissage » seraient des faux positifs.
Future<void> semer({
  required List<IaPronostic> pronostics,
  Map<String, double>? poidsDepart,
  bool verifierNombre = true,
  bool autoriserVide = false,

  /// Σ attendue AU CHARGEMENT. Par défaut 1,26 : c'est le fait mesuré pour une
  /// installation vierge (somme BRUTE des littéraux du constructeur). Un
  /// montage peut passer 1,0 pour étudier un départ DÉJÀ projeté ; sans ce
  /// paramètre, la garde rendrait l'expérience impossible. La garde n'est donc
  /// pas supprimée, elle est rendue explicite : le contrôle « `fromJson` ne
  /// projette pas » reste exactement aussi strict, il porte simplement sur la
  /// valeur déclarée.
  double? sigmaAttendue,
}) async {
  final w = poidsDepart ?? poidsInitiaux();
  final sigma = sigmaAttendue ?? sommeCle(w, kCles);
  SharedPreferences.setMockInitialValues(<String, Object>{
    'ia_precision_migrated_v3': true,
    // Poids de départ tels que fournis (bruts Σ = 1,26 ou projetés Σ = 1,00).
    kPoidsKey: json.encode(<String, dynamic>{
      ...w,
      'nbMisesAJour': 0,
      'calibrationScore': 50.0,
    }),
    'ia_seuils_v1': json.encode(<String, dynamic>{}),
    'ia_precision_v2': json.encode(<String, dynamic>{}),
    'ia_stats_labels_v1': json.encode(<String, dynamic>{}),
    'ia_stats_types_v1': <String>[],
    'ia_journal_v2': <String>[],
    'ia_pronostics_v2': pronostics.map((p) => json.encode(p.toJson())).toList(),
  });
  SharedPreferences.resetStatic();
  await IaMemoryService.instance.recharger();

  final mem = IaMemoryService.instance;
  expect(mem.poids.nbMisesAJour, 0,
      reason: 'GARDE : la mémoire doit être VIERGE (0 mise à jour)');
  if (autoriserVide && pronostics.isEmpty) {
    // État volontairement VIERGE : la garde « non vide » n'a pas d'objet.
  } else if (verifierNombre) {
    expect(mem.pronostics.length, pronostics.length,
        reason:
            'GARDE : les ${pronostics.length} pronostics semés doivent être '
            'chargés (obtenu : ${mem.pronostics.length})');
  } else {
    // Le plafond `_maxPronostics = 600` et la purge à 90 jours peuvent réduire
    // la liste : on vérifie alors seulement qu'elle n'est PAS vide, ce qui
    // suffit à écarter le faux positif « mémoire vide = aucun apprentissage ».
    expect(mem.pronostics, isNotEmpty,
        reason: 'GARDE : la mémoire ne doit pas être VIDE');
  }
  // GARDE CRUCIALE : `fromJson` ne projette pas. La somme relue doit être
  // EXACTEMENT celle qui a été écrite — sinon la projection aurait eu lieu au
  // chargement, ce qui est interdit et invaliderait toute mesure de cycle.
  expect(sommeCle(poidsEffectifs(), kCles), closeTo(sigma, 1e-9),
      reason: 'GARDE : au chargement, Σ doit valoir $sigma '
          'telle qu écrite (poids non projetés)');
}

/// Réécrit INTÉGRALEMENT la liste des pronostics dans le stockage, avec les
/// sérialiseurs de production, puis recharge par `recharger()` → `_load()` →
/// `fromJson`.
///
/// C'est le chemin d'un téléphone qui reçoit une mise à jour de ses pronostics.
/// Ce n'est PAS un moteur : aucune formule n'est exécutée, seule la DONNÉE
/// d'entrée est remplacée. Les poids ne sont pas touchés (les clés de poids
/// restent celles écrites par `_save()`).
class IaStockageReecriture {
  static Future<void> reecrire(List<IaPronostic> pronostics) async {
    final prefs = await SharedPreferences.getInstance();
    final liste = pronostics.map((p) => json.encode(p.toJson())).toList();
    // ⚠️ DÉFAUT MESURÉ, CORRIGÉ ICI — LA PREMIÈRE VERSION ÉCRIVAIT AU MAUVAIS ENDROIT.
    //    `_save()` n'écrit PAS seulement `ia_pronostics_v2` : quand
    //    `_useCompression` est vrai et qu'il y a plus de 20 pronostics, il
    //    écrit une copie **gzip+base64** dans `ia_pronostics_v2_gz` et
    //    **SUPPRIME** la clé non compressée. `_load()` lit `_gz` EN PRIORITÉ et
    //    n'utilise la clé simple qu'en repli.
    //    MESURE du défaut : après 30 cycles (donc > 20 pronostics), une
    //    `reecrire()` ne changeait RIEN à ce que voyait le moteur —
    //    `p.scoresCriteres['1'].gains` restait 97.37997162130193 en RAM alors
    //    que la clé simple contenait bien 93.04037756763643. Le balayage de
    //    corrélation était donc MUET : un faux négatif total, imputable au
    //    harnais et non au moteur. On écrit désormais les DEUX représentations,
    //    comme le fait la production, et le rechargement relit la bonne.
    await prefs.setStringList('ia_pronostics_v2', liste);
    final jsonStr = json.encode(pronostics.map((p) => p.toJson()).toList());
    await prefs.setString(
      'ia_pronostics_v2_gz',
      base64Encode(GZipCodec().encode(utf8.encode(jsonStr))),
    );
    await IaMemoryService.instance.recharger();
  }
}

// ─────────────────────────── Poids de départ projetés ──────────────────────

/// Les 19 poids du constructeur RAMENÉS dans l'ensemble des contraintes
/// (Σ = 1,00 · part enrichie dans [0,18 ; 0,40]) par la **projection de
/// production elle-même** (`IaPoidsAdaptatifs.effectif()` → `clamp()`), et non
/// par une formule recopiée ici.
///
/// ⚠️ POURQUOI CETTE FONCTION EXISTE
/// ─────────────────────────────────
/// Partir de Σ = 1,26 fait subir à la table un **choc de renormalisation**
/// (−14,7 % sur la base, −27,3 % sur les enrichis) qui n'a rien à voir avec
/// l'information apportée par les courses. Un harnais qui compare une variation
/// de poids à une contribution d'estimation SANS neutraliser ce choc mesure
/// les deux ensemble et conclut à tort à une déformation du signal.
/// Partir d'une table DÉJÀ conforme isole ce qui vient réellement des données.
Map<String, double> poidsNormalisesDeDepart() => <String, double>{
      for (final k in kCles) k: IaPoidsAdaptatifs.effectif().getPoids(k),
    };

/// Somme par groupe et part enrichie. Sert à vérifier qu'une table est dans
/// l'ensemble des contraintes AVANT de l'utiliser comme point de départ.
String etatGroupes(Map<String, double> m) {
  var sb = 0.0;
  var se = 0.0;
  for (final k in kCles) {
    if (kBase.contains(k)) {
      sb += m[k] ?? 0.0;
    } else {
      se += m[k] ?? 0.0;
    }
  }
  final t = sb + se;
  return 'Σ=${f12(t)} base=${f12(sb)} enr=${f12(se)} '
      'part=${t == 0 ? 'n/a' : f12(se / t)}';
}

/// Applique la projection de PRODUCTION à une table arbitraire (via `clamp()`
/// sur un modèle construit à partir de [m]). Aucune formule n'est recopiée :
/// c'est le même code que la production.
Map<String, double> projeterTable(Map<String, double> m) => _projeter(m);

Map<String, double> _projeter(Map<String, double> m) {
  final w = IaPoidsAdaptatifs(
    forme: m['forme']!,
    gains: m['gains']!,
    record: m['record']!,
    cote: m['cote']!,
    constance: m['constance']!,
    victoires: m['victoires']!,
    discipline: m['discipline']!,
    distSpec: m['distSpec']!,
    jockey: m['jockey']!,
    repos: m['repos']!,
    hippo: m['hippo']!,
    entraineur: m['entraineur']!,
    elo: m['elo']!,
    terrain: m['terrain']!,
    divergence: m['divergence']!,
    poidsRel: m['poidsRel']!,
    progression: m['progression']!,
    mouvCote: m['mouvCote']!,
    placeDepart: m['placeDepart']!,
  );
  w.clamp();
  return <String, double>{for (final k in kCles) k: w.getPoids(k)};
}

/// Rang de Spearman entre deux séries indexées par les mêmes clés.
/// Sert à mesurer si la projection conserve l'ORDRE du signal : la contrainte
/// de somme interdit que tout monte, mais elle n'interdit pas que l'ordre des
/// poids respecte celui des coefficients.
double spearman(
    List<String> cles, Map<String, double> a, Map<String, double> b) {
  final n = cles.length;
  List<int> rangs(Map<String, double> m) {
    final tri = List<String>.from(cles)
      ..sort((x, y) => (m[x] ?? 0).compareTo(m[y] ?? 0));
    final r = <String, int>{};
    for (var i = 0; i < tri.length; i++) {
      r[tri[i]] = i;
    }
    return <int>[for (final k in cles) r[k]!];
  }

  final ra = rangs(a);
  final rb = rangs(b);
  var d2 = 0.0;
  for (var i = 0; i < n; i++) {
    final d = (ra[i] - rb[i]).toDouble();
    d2 += d * d;
  }
  return 1.0 - (6.0 * d2) / (n * (n * n - 1));
}

// ──────────────────────── Déroulement d'un cycle réel ──────────────────────

/// Issue d'un cycle d'apprentissage, au sens de V6.
///
/// Distingue explicitement ce que l'ancien atelier confondait :
///   • une ABSENCE LÉGITIME d'estimation (corpus insuffisant) ;
///   • un DÉFAUT DE RACCORDEMENT (l'estimation a eu lieu, le diagnostic n'est
///     pas publié) ;
///   • un apprentissage effectif complet.
enum IssueCycle {
  /// `_apprendreV6` n'a rien estimé : moins de 3 courses exploitables, ou moins
  /// de 3 courses à gagnant identifié. C'est un comportement CORRECT, pas une
  /// panne. Aucun θ n'est fabriqué, aucun poids n'est écrit.
  legitime,

  /// Une entrée de journal de méthode `v6` a été écrite, mais elle ne porte pas
  /// de `DiagnosticV6` structuré. C'est un DÉFAUT DE RACCORDEMENT : la mesure
  /// est impossible, et le harnais doit le dire au lieu de lire une valeur
  /// périmée laissée par un cycle antérieur.
  raccordement,

  /// Estimation V6 effectuée, diagnostic structuré publié, poids écrits.
  appris,
}

/// Résultat d'UNE mise à jour réelle du moteur.
///
/// Toutes les grandeurs sont LUES dans le `DiagnosticV6` publié par la
/// production, jamais calculées par l'atelier.
class Cycle {
  /// Poids AVANT l'appel, lus par `getPoids`.
  final Map<String, double> avant;

  /// Poids APRÈS l'appel, lus par `getPoids`.
  final Map<String, double> obtenu;

  /// Diagnostic structuré publié par V6 — `null` si aucune estimation n'a eu
  /// lieu (voir [issue]).
  final DiagnosticV6? diagnostic;

  /// Issue du cycle. Voir [IssueCycle].
  final IssueCycle issue;

  /// `nbMisesAJour` après le cycle.
  final int nbMisesAJour;

  /// Vrai si `enregistrerResultat` a rapporté une écriture ET que le compteur
  /// de mises à jour a progressé : l'apprentissage a réellement tourné.
  final bool aAppris;

  const Cycle({
    required this.avant,
    required this.obtenu,
    required this.diagnostic,
    required this.issue,
    required this.nbMisesAJour,
    required this.aAppris,
  });

  // ── Lectures des grandeurs V6, par critère ──────────────────────────────

  /// θ du critère, ou `null` si le critère n'est pas publié.
  ///
  /// ⚠️ `null` ≠ 0 : un critère non publié n'a pas de coefficient connu. Le
  /// remplacer par 0 ferait passer une absence de mesure pour une mesure nulle.
  double? theta(String c) => diagnostic?.parCritere(c)?.theta;

  /// σ du critère — `double.infinity` si non identifiable, `null` s'il n'est
  /// pas publié.
  double? sigma(String c) => diagnostic?.parCritere(c)?.ecartType;

  /// Statistique de Wald du critère — `null` si σ est infini OU si le critère
  /// n'est pas publié.
  double? z(String c) => diagnostic?.parCritere(c)?.z;

  /// Poids du critère AVANT estimation, avant projection.
  double? poidsAvant(String c) => diagnostic?.parCritere(c)?.poidsAvant;

  /// Poids du critère APRÈS estimation ET projection (valeur écrite).
  double? poidsApres(String c) => diagnostic?.parCritere(c)?.poidsApres;

  /// `poidsApres − poidsAvant`, publiée par V6.
  double? variation(String c) => diagnostic?.parCritere(c)?.variation;

  /// Part de la variation imputable à la PROJECTION et non à l'estimation.
  double? effetProjection(String c) => diagnostic?.parCritere(c)?.effetProjection;

  /// Vrai si la projection a ramené ce poids sur une de ses bornes.
  bool? sature(String c) => diagnostic?.parCritere(c)?.sature;

  /// Motif d'indétermination, ou `null` si le critère n'est pas publié.
  MotifIndetermination? motif(String c) => diagnostic?.parCritere(c)?.motif;

  /// Table `θ` sur les 19 critères — `null` si aucune estimation.
  Map<String, double>? get thetas => diagnostic == null
      ? null
      : <String, double>{
          for (final c in diagnostic!.criteres) c.critere: c.theta,
        };

  /// Table `σ` sur les 19 critères — `null` si aucune estimation.
  Map<String, double>? get sigmas => diagnostic == null
      ? null
      : <String, double>{
          for (final c in diagnostic!.criteres) c.critere: c.ecartType,
        };

  /// Critères dont σ est infini (non identifiables).
  List<String> get nonEstimables => diagnostic == null
      ? const <String>[]
      : <String>[for (final c in diagnostic!.nonEstimables) c.critere];

  /// Critères dont le poids écrit est sur une borne.
  List<String> get satures => diagnostic == null
      ? const <String>[]
      : <String>[for (final c in diagnostic!.satures) c.critere];

  /// Variation RÉELLEMENT OBTENUE sur les poids, lue sur le service.
  double variationObtenue(String c) =>
      (obtenu[c] ?? 0.0) - (avant[c] ?? 0.0);
}

/// Exécute UNE mise à jour réelle et capture l'état avant/après et le
/// diagnostic publié.
///
/// C'est `enregistrerResultat()` — méthode de PRODUCTION — qui déclenche
/// `_apprendreV6()`. L'atelier n'appelle aucun mécanisme interne.
///
/// ★ §6.3 (16/12/2026) — CADENCE HEBDOMADAIRE NEUTRALISÉE DANS L'ATELIER.
///
/// `_apprendreV6` est désormais soumis à une porte de cadence hebdomadaire
/// (`kCadenceReestimationV6`, 7 jours). Or cet atelier a pour OBJET d'étudier
/// l'ESTIMATEUR V6 : il enchaîne 20, 40, 80 cycles pour observer la
/// convergence, la pénalisation, la colinéarité, les bornes. Avec la porte
/// fermée, tous les cycles 2..n rendent `IssueCycle.legitime` — non pas une
/// panne, mais une absence d'estimation VOULUE par la cadence — et l'atelier
/// ne mesurerait plus rien (mesuré : `θ` reste identique, `nbMisesAJour`
/// reste à 1).
///
/// On demande donc explicitement que la cadence soit DUE avant chaque cycle.
/// C'est la seule entorse, elle est NOMMÉE (`forcerCadenceV6PourTest`), elle
/// est documentée, et elle ne peut pas atteindre la production : la méthode
/// est `@visibleForTesting`. La garde de cadence elle-même n'est pas
/// modifiée d'un caractère — `v6_s63_cadence_hebdomadaire_test.dart` ne passe
/// PAS par cet atelier et continue de la vérifier sur le service réel.
///
/// ⚠️ NE JAMAIS appeler cet atelier pour PROUVER une cadence. Il la contourne
///    par construction.
Future<Cycle> executerCycle({
  required String courseKey,
  required List<int> arrivee,
}) async {
  final mem = IaMemoryService.instance;
  // §6.3 — la cadence doit être due pour que ce cycle puisse estimer.
  mem.forcerCadenceV6PourTest();
  final avant = poidsEffectifs();
  final j0 = mem.journal.length;
  final nb0 = mem.poids.nbMisesAJour;

  final ecrit = await mem.enregistrerResultat(
    courseKey: courseKey,
    arriveeReelle: arrivee,
  );

  final obtenu = poidsEffectifs();
  final appris = ecrit && mem.poids.nbMisesAJour > nb0;

  // ── Lecture de l'entrée de journal écrite PENDANT ce cycle ────────────────
  // On ne lit PAS `dernierDiagnosticV6` en premier : ce champ conserve la
  // dernière estimation et peut donc être PÉRIMÉ si ce cycle n'a rien estimé.
  //
  // ★ ORDRE DU GETTER — MESURÉ : `IaMemoryService.journal` rend
  // `_journal.reversed`, c'est-à-dire du PLUS ANCIEN au plus récent, alors que
  // le stockage interne insère en tête (`_journal.insert(0, …)`). Les entrées
  // AJOUTÉES pendant ce cycle sont donc les DERNIÈRES de la liste. Une lecture
  // par `take(n)` (ma première version) relisait les plus anciennes entrées de
  // la fenêtre — soit toujours le diagnostic du cycle 1 — et produisait des
  // mesures périmées : `nbCourses` restait à 13 et `Σθ` à 11,882453 aux cycles
  // 20, 40 et 79 alors que le moteur journalisait 92 courses et Σθ = 14,7792.
  JournalEntree? entree;
  for (var i = mem.journal.length - 1; i >= j0 && i >= 0; i--) {
    if (mem.journal[i].methode == 'v6') {
      entree = mem.journal[i];
      break;
    }
  }

  // Une estimation EFFECTIVE écrit toujours une entrée (ia_memory_service
  // l.5050) ET incrémente `nbMisesAJour` (l.4971) : ces deux témoins doivent
  // concorder. Leur désaccord est un défaut de raccordement, pas une absence.
  final bool entreeV6 = entree != null;
  final DiagnosticV6? diagnostic = entree?.diagnosticV6;

  final IssueCycle issue;
  if (!entreeV6) {
    // Aucune entrée V6 : soit corpus insuffisant (< 3 courses), soit échec
    // précoce de l'estimation. Dans les deux cas le moteur n'a rien publié.
    issue = IssueCycle.legitime;
  } else if (diagnostic == null) {
    issue = IssueCycle.raccordement;
  } else {
    issue = IssueCycle.appris;
  }

  // GARDE DE COHÉRENCE : une entrée V6 sans incrément de compteur, ou un
  // incrément sans entrée, signalent un raccordement cassé. On le rend visible
  // au lieu de le laisser produire des mesures silencieusement fausses.
  if (entreeV6 && !appris) {
    throw StateError(
        'DÉFAUT DE RACCORDEMENT : une entrée de journal v6 a été écrite mais '
        '`nbMisesAJour` n a pas progressé ($nb0 → ${mem.poids.nbMisesAJour}). '
        'Les poids et le compteur ne peuvent pas être désynchronisés.');
  }
  if (diagnostic != null && !appris) {
    throw StateError(
        'DÉFAUT DE RACCORDEMENT : un DiagnosticV6 a été publié mais '
        '`nbMisesAJour` n a pas progressé ($nb0 → ${mem.poids.nbMisesAJour}).');
  }

  return Cycle(
    avant: avant,
    obtenu: obtenu,
    diagnostic: diagnostic,
    issue: issue,
    nbMisesAJour: mem.poids.nbMisesAJour,
    aAppris: appris,
  );
}

/// Semence + exécution d'un cycle unique, en repartant des poids initiaux.
///
/// [historique] est un historique DÉJÀ RÉSOLU ; [cibleKey] est un pronostic non
/// résolu de même discipline, dont on fournit l'arrivée.
///
/// ⚠️ GARDE : le cycle DOIT avoir estimé. Sans cette garde, un montage
///    silencieusement vide produirait des mesures nulles présentées comme des
///    résultats. Un appelant qui veut observer une absence d'appris doit
///    utiliser [executerCycle] directement, et lire `issue`.
Future<Cycle> cycleIsole({
  required List<IaPronostic> historique,
  required String cibleKey,
  required List<int> arrivee,
  Map<String, double>? poidsDepart,
}) async {
  final depart = poidsDepart ?? poidsInitiaux();
  await semer(
    pronostics: <IaPronostic>[
      ...historique,
      pronostic(
        courseKey: cibleKey,
        date: DateTime.now().subtract(const Duration(days: 2)),
        resolu: false,
      )
    ],
    poidsDepart: depart,
    sigmaAttendue: sommeCle(depart, kCles),
  );
  final c = await executerCycle(courseKey: cibleKey, arrivee: arrivee);
  expect(c.issue, IssueCycle.appris,
      reason: 'ce montage doit produire une estimation V6 complète. Issue '
          'observée : ${c.issue.name}. Si elle est « legitime », le corpus est '
          'insuffisant (< 3 courses à gagnant identifié) : c est un défaut de '
          'montage, pas un résultat. Si elle est « raccordement », le moteur a '
          'estimé mais n a pas publié son diagnostic : c est un défaut du '
          'service.');
  return c;
}

/// CONTRE-ÉPREUVE — deux exécutions réelles identiques depuis les poids
/// initiaux doivent produire des variations IDENTIQUES.
///
/// C'est ce qui autorise à comparer deux configurations mesurées séparément :
/// sans cette garde, toute différence observée pourrait provenir d'un état
/// résiduel du singleton et non de la différence étudiée.
Future<bool> deterministicite(Future<Cycle> Function() executer) async {
  final a = await executer();
  final b = await executer();
  final (ecartMax, _, _) = ecart(a.obtenu, b.obtenu, seuil: 0.0);
  return ecartMax <= 1e-12;
}

// ───────────── Lecture diagnostique des corrélations (IA Stats) ────────────

/// Paires corrélées mémorisées par le moteur, telles quelles (`r` inclus).
///
/// ⚠️ USAGE STRICTEMENT DIAGNOSTIQUE. `_detecterCorrelationsCriteres`
///    (ia_memory_service l.5168) peuple cette table avec `r ≥ 0,65` et l'écrase
///    intégralement à chaque passage. Depuis la suppression de l'ancien
///    estimateur, elle n'influence AUCUN coefficient : V6 est pénalisé
///    (ρ = 1e-2), donc la Hessienne est définie positive même en présence de
///    colinéarité parfaite, et il n'y a plus rien à geler. Cette table ne sert
///    qu'à l'affichage IA Stats.
Map<String, double> correlationsMemorisees() =>
    Map<String, double>.from(IaMemoryService.instance.poids.correlations);

/// Paires dont `r >= 0.85`, seuil historique du gel supprimé.
///
/// Conservée UNIQUEMENT pour mesurer ce que la table contient encore, et pour
/// documenter que ce seuil ne gouverne plus rien. Aucune assertion de
/// comportement ne doit s'appuyer dessus.
Map<String, double> pairesAuSeuilHistorique() => <String, double>{
      for (final e in correlationsMemorisees().entries)
        if (e.value >= 0.85) e.key: e.value,
    };
