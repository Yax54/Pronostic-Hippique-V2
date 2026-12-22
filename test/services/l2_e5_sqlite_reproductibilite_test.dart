// ═══════════════════════════════════════════════════════════════════════════
//  CHANTIER 56 — LOT 2 / É5 — REPRODUCTIBILITÉ RÉELLE DEPUIS SQLITE
//  L2-5.1, L2-5.5, L2-5.8, L2-5.9, L2-5.10 (volet persistance)
//
//  ── OBJET ────────────────────────────────────────────────────────────────
//
//  Les harnais É5 antérieurs démontrent la reproductibilité de T₀ à partir
//  d'un instantané produit EN MÉMOIRE par `analyserCourseAvecBruts`.
//
//  ⚠️ CE N'EST PAS LA MÊME CHOSE QUE LA REPRODUCTIBILITÉ DEPUIS LE DISQUE.
//     Un instantané en mémoire peut très bien se reproduire lui-même et
//     n'avoir JAMAIS été sérialisé correctement. Le présent fichier ferme
//     cette distance : il exécute la chaîne COMPLÈTE
//
//        capture (moteur)
//          → persistance transactionnelle (5 tables SQLite)
//            → FERMETURE du dépôt
//              → RÉOUVERTURE (nouvelle connexion, nouveau dépôt)
//                → `relire` avec contrôle d'intégrité
//                  → `ParametresFigesT0` reconstruits DEPUIS LE CONTENU STOCKÉ
//                    → `controlerCourseT0` en mode REJEU
//
//     et compare le résultat à celui obtenu avec l'instantané d'origine.
//
//  ── CE QUE CE FICHIER N'EST PAS ──────────────────────────────────────────
//
//  • Ce n'est PAS une reconstruction depuis les paramètres courants : le
//    rejeu lit `instantane.parametres`, qui vient du disque. Q6 le MESURE en
//    provoquant un écart réel entre les poids courants et les poids figés.
//  • Ce n'est PAS une nouvelle mécanique de persistance : `CycleT0`,
//    `PersistanceT0` et `DepotSqlite` sont RÉUTILISÉS tels quels.
//  • Ce n'est PAS un test de l'apprentissage : Q5 mesure que l'apprentissage
//    post-T₀ ne change RIEN au rejeu, ce qui est une NON-FUITE, pas une
//    démonstration d'apprentissage (celle-ci appartient à É5/T2-T3).
//
//  ── PRINCIPE DE MESURE ───────────────────────────────────────────────────
//
//  Chaque grandeur est comparée à 1e-9, seuil identique à
//  `kToleranceRejeuT0`. Aucun attendu n'est dérivé de ce que la base rend :
//  les valeurs de référence viennent de l'instantané PRODUIT par le moteur,
//  conservé en mémoire pendant toute la durée du test.
// ═══════════════════════════════════════════════════════════════════════════

import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:pronostic_hippique/data/connaissances/_adapters/depot_sqlite.dart';
import 'package:pronostic_hippique/models/zt_models.dart';
import 'package:pronostic_hippique/services/cote_tracker_service.dart';
import 'package:pronostic_hippique/services/cycle_t0.dart';
import 'package:pronostic_hippique/services/elo_service.dart';
import 'package:pronostic_hippique/services/ia_memory_models.dart';
import 'package:pronostic_hippique/services/ia_memory_service.dart';
import 'package:pronostic_hippique/services/ia_pronostic_engine.dart';
import 'package:pronostic_hippique/services/instantane_t0.dart';

// ─── Tolérance : identique au garde-fou de rejeu (L2-5.3) ──────────────────
const double _kTol = 1e-9;

// ─── Horloge figée : la reproductibilité ne doit pas dépendre de la machine ─
final DateTime _t0 = DateTime.utc(2026, 3, 17, 9, 41, 7, 123);

// ═══════════════════════════════════════════════════════════════════════════
//  1. FIXTURES — identiques au harnais É5, pour que les mesures soient
//     comparables d'un fichier à l'autre.
// ═══════════════════════════════════════════════════════════════════════════

ZtPartant _p(int n, {String? cote, String? musique}) => ZtPartant(
      numero: '$n',
      nom: 'CHEVAL_$n',
      driver: 'D$n',
      entraineur: 'E$n',
      proprietaire: 'P$n',
      gains: '${1000 * n}',
      record: '1\'10"${n % 10}',
      musique: musique ?? '1a2a3a${(n % 5) + 1}a',
      cote: cote ?? '${3.0 + n}',
      ageSexe: '5 M',
      poids: 57.0 + n,
      placeDepartInt: n,
      joursRepos: 10 + n,
      hippodromeActuel: 'VINCENNES',
      statsJockeyCsv: 'J$n|15|40|12',
      statsHippodromeCsv: 'V|20|45|15',
      statsEntraineurCsv: 'E$n|12|33|8',
      eloRating: 1500.0 + n * 12.0,
      eloNbCourses: 18,
      eloVariationMois: 3.0,
      statsTerrainCsv: 'bon|6|2|4',
      gainsDernierAn: n * 5000,
    );

ZtCourse _course({
  int nbPartants = 9,
  String dateStr = '22112026',
  String heure = '14:15',
  int numCourse = 3,
}) =>
    ZtCourse(
      numCourse: numCourse,
      anchor: 'R1C$numCourse',
      nom: 'PRIX_E5_SQLITE',
      heure: heure,
      distance: '2700',
      prix: '50000',
      type: 'Trot Attelé',
      piste: 'Sable',
      categorie: 'D',
      isQuinte: true,
      pronosticZt: const [1, 2, 3, 4, 5],
      partants: List.generate(nbPartants, (i) => _p(i + 1)),
      dateStr: dateStr,
    );

/// Clé de cache de `CoteTrackerService` pour une course : `R1C<num>_<date>`,
/// forme que le service construit lui-même (`_buildCourseKey`).
String _cleCourse(ZtCourse c) => 'R1C${c.numCourse}_${c.dateStr}';


// ═══════════════════════════════════════════════════════════════════════════
//  2. COMPARAISONS EXPLICITES
// ═══════════════════════════════════════════════════════════════════════════

/// Écart maximal entre deux jeux de paramètres figés, champ par champ.
///
/// ⚠️ Aucun champ n'est omis : un champ non comparé serait un angle mort
///    exactement là où la sérialisation pourrait perdre de l'information.
double _ecartParametres(ParametresFigesT0 a, ParametresFigesT0 b) {
  var max = 0.0;

  void cmpNum(double? x, double? y, String nom) {
    if (x == null && y == null) return;
    if (x == null || y == null) {
      // L'un est nul et pas l'autre : écart INFINI, pas un silence.
      max = double.infinity;
      return;
    }
    final d = (x - y).abs();
    if (d > max) max = d;
  }

  // Poids effectifs : mêmes clés, mêmes valeurs.
  //
  // ⚠️ CINQUIÈME ERREUR DE MON PROPRE HARNAIS, MESURÉE ET CONSERVÉE ICI.
  //    J'avais écrit `if (ka != kb) return double.infinity;`. Mesure obtenue
  //    sur un aller-retour disque parfaitement fidèle :
  //        ONLYREF=[]   ONLYRELU=[]   (aucune clé d'un côté seulement)
  //        REFKEYS et RELUK = les 19 mêmes clés, dans le même ordre
  //        ET POURTANT `keySetsEqual=false`, et `_ecartParametres` = Infinity.
  //    Cause réelle : en Dart, `Set` n'override PAS `operator==` — deux `Set`
  //    de CONTENU identique sont INÉGAUX par `!=`, qui compare les identités.
  //    L'infini ne venait donc pas de la persistance : il venait de ma
  //    comparaison. La sérialisation, elle, était fidèle.
  //    ⇒ comparaison par CONTENU, jamais par identité d'instance.
  final ka = a.poidsEffectifs.keys.toSet();
  final kb = b.poidsEffectifs.keys.toSet();
  if (ka.difference(kb).isNotEmpty || kb.difference(ka).isNotEmpty) {
    return double.infinity;
  }
  for (final k in ka) {
    cmpNum(a.poidsEffectifs[k], b.poidsEffectifs[k], 'poidsEffectifs[$k]');
  }

  cmpNum(a.calibration, b.calibration, 'calibration');
  cmpNum(a.minS, b.minS, 'min_s');
  cmpNum(a.maxS, b.maxS, 'max_s');
  cmpNum(a.rangeS, b.rangeS, 'range_s');
  cmpNum(a.ratioNorme, b.ratioNorme, 'ratio_norme');

  if (a.normalisationEffectuee != b.normalisationEffectuee) {
    return double.infinity;
  }
  if (a.motifSortie != b.motifSortie) return double.infinity;

  return max;
}

/// Écart maximal sur les 19 critères d'un partant, entre deux instantanés.
///
/// Les 19 champs sont énumérés UN PAR UN : `ScoresCriteres` n'expose pas de
/// `toJson` générique ici, et une énumération explicite rend impossible
/// l'oubli silencieux d'un critère.
double _ecartCriteres(ScoreBrutT0 a, ScoreBrutT0 b) {
  final x = a.criteres;
  final y = b.criteres;
  final paires = <String, List<double>>{
    'forme': [x.forme, y.forme],
    'gains': [x.gains, y.gains],
    'record': [x.record, y.record],
    'cote': [x.cote, y.cote],
    'constance': [x.constance, y.constance],
    'victoires': [x.victoires, y.victoires],
    'discipline': [x.discipline, y.discipline],
    'distSpec': [x.distSpec, y.distSpec],
    'jockey': [x.jockey, y.jockey],
    'repos': [x.repos, y.repos],
    'hippo': [x.hippo, y.hippo],
    'entraineur': [x.entraineur, y.entraineur],
    'elo': [x.elo, y.elo],
    'terrain': [x.terrain, y.terrain],
    'divergence': [x.divergence, y.divergence],
    'poidsRel': [x.poidsRel, y.poidsRel],
    'progression': [x.progression, y.progression],
    'mouvCote': [x.mouvCote, y.mouvCote],
    'placeDepart': [x.placeDepart, y.placeDepart],
  };
  var max = 0.0;
  for (final e in paires.entries) {
    final d = (e.value[0] - e.value[1]).abs();
    if (d > max) max = d;
  }
  return max;
}

/// Écart maximal sur l'ENSEMBLE des bruts, appariés par numéro.
///
/// Rend `infinity` si les champs ne sont pas identiques : un partant manquant
/// est un écart, pas une absence neutre.
double _ecartBrutsGlobaux(InstantaneT0 a, InstantaneT0 b) {
  final na = a.bruts.map((e) => e.numero).toSet();
  final nb = b.bruts.map((e) => e.numero).toSet();
  // ⚠️ Même piège que ci-dessus : `Set` n'a pas d'égalité par valeur en Dart.
  if (na.difference(nb).isNotEmpty || nb.difference(na).isNotEmpty) {
    return double.infinity;
  }

  var max = 0.0;
  for (final sa in a.bruts) {
    final sb = b.bruts.firstWhere((e) => e.numero == sa.numero);
    final dScore = (sa.scoreBrut - sb.scoreBrut).abs();
    if (dScore > max) max = dScore;
    final dCrit = _ecartCriteres(sa, sb);
    if (dCrit > max) max = dCrit;
  }
  return max;
}

// ═══════════════════════════════════════════════════════════════════════════
//  3. PREUVES
// ═══════════════════════════════════════════════════════════════════════════

void main() {
  late Directory racine;
  late String chemin;

  setUpAll(() {
    sqfliteFfiInit();
  });

  setUp(() async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    EloService.instance.viderMemoirePourResetComplet();

    // ⚠️ ISOLATION DU SINGLETON — DÉFAUT MESURÉ DANS MON PROPRE HARNAIS.
    //
    //   Mesure : `SharedPreferences.setMockInitialValues({})` vide le DISQUE
    //   simulé, mais NE TOUCHE PAS la RAM de `IaMemoryService.instance`. Après
    //   un test ayant appris 12 courses, la mesure rendait :
    //       B_PPD_SANS_RECHARGER = [trot_attele]   ← RAM polluée
    //       B_PPD_APRES_RECHARGER = []             ← isolation restaurée
    //       B_EFF_forme = 0.2112676056338028 (repli global), B_NBMAJ = 0
    //   C'est CETTE pollution qui produisait, dans Q4/Q6, l'égalité
    //   « poids figé == poids courant » — pas le moteur.
    //
    //   ⇒ `recharger()` est le mécanisme EXISTANT de rechargement depuis le
    //     disque (le même que celui utilisé après une restauration de
    //     sauvegarde). Aucune API de test n'est inventée : on réutilise le
    //     chemin de production pour remettre la RAM en phase avec un disque
    //     vierge. Indépendance à l'ordre d'exécution (ARB-50) préservée.
    await IaMemoryService.instance.recharger();

    racine = Directory.systemTemp.createTempSync('l2_e5_sqlite_');
    chemin = '${racine.path}/pronostic.db';

    // ⚠️ PRÉALABLE ASSERTÉ, PAS SUPPOSÉ : chaque test vérifie lui-même que
    //    l'état de départ est bien vierge. Sans cela, l'isolation serait
    //    supposée et une régression future passerait inaperçue.
    expect(IaMemoryService.instance.poids.poidsParDiscipline, isEmpty,
        reason: '★ isolation : la table de discipline doit être VIDE au départ, '
            'sinon le repli global ne s\'appliquerait pas et les mesures de '
            'poids effectifs changeraient de source');
    expect(IaMemoryService.instance.poids.nbMisesAJour, equals(0),
        reason: '★ isolation : aucun apprentissage ne doit être hérité');
  });

  tearDown(() async {
    EloService.instance.viderMemoirePourResetComplet();
    if (racine.existsSync()) racine.deleteSync(recursive: true);
  });

  /// Ouvre un dépôt NEUF sur le même fichier. Chaque appel crée une connexion
  /// distincte : c'est ce qui rend « fermeture puis réouverture » mesurable.
  Future<DepotSqlite> ouvrir() async {
    final d = DepotSqlite(chemin: chemin, fabrique: databaseFactoryFfi);
    await d.ouvrir();
    return d;
  }

  // ═══════════════════════════════════════════════════════════════════════
  //  Q1 — L2-5.1 / L2-5.5 : le cycle écrit, et la relecture retrouve CE QUI
  //       A ÉTÉ PRODUIT, pas autre chose.
  // ═══════════════════════════════════════════════════════════════════════
  test('Q1 — capture → persistance → relecture : l\'instantané relu est '
      'IDENTIQUE à celui produit', () async {
    final c = _course();
    final depot = await ouvrir();
    final cycle = CycleT0(depot);

    // Référence INDÉPENDANTE : l'instantané produit par le moteur, gardé.
    final capture = IaPronosticEngine.analyserCourseAvecBruts(c, instantT0: _t0);
    expect(capture.capturee, isTrue,
        reason: '★ préalable : sans capture, Q1 ne mesurerait qu\'un refus. '
            'Motif : ${capture.motifSansCapture}');

    final r = await cycle.executer(c, instantT0: _t0);
    expect(r.issue, IssueCycleT0.captureEcrite,
        reason: '★ le cycle doit ÉCRIRE, pas se contenter de constater. '
            'Diagnostic : ${r.diagnostic}');

    // Le cycle lui-même a confronté la relecture ; on refait la mesure ici
    // pour ne pas dépendre de son propre verdict (anti-tautologie).
    final relu = await cycle.relireReference(capture.instantane!.cleIdentite);
    expect(relu, isNotNull,
        reason: '★ l\'identité « ${capture.instantane!.cleIdentite} » doit '
            'être retrouvée dans la base après écriture');

    // Empreinte : elle est RECALCULÉE depuis le contenu relu, donc elle
    // prouve que le contenu stocké est complet et non tronqué.
    expect(relu!.empreinte, equals(capture.instantane!.empreinte),
        reason: '★ l\'empreinte relue doit être celle produite ; une empreinte '
            'égale sur un contenu tronqué est impossible, elle est recalculée');
    expect(relu.integre(), isTrue,
        reason: '★ le contenu relu doit être intègre (empreinte == contenu)');

    await cycle.fermer();
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  Q2 — L2-5.1 : REDÉMARRAGE. Fermeture, réouverture par une NOUVELLE
  //       connexion, relecture, rejeu. Les bruts, les 19 critères, les
  //       normalisés, les rangs et la confiance sont confrontés à 1e-9.
  // ═══════════════════════════════════════════════════════════════════════
  test('Q2 — fermeture puis RÉOUVERTURE : rejeu depuis le disque identique '
      'à 1e-9 (bruts, 19 critères, normalisés, rangs, confiance)', () async {
    final c = _course();

    // ── 1. Référence : production + contrôle EN MÉMOIRE (avant tout disque).
    final capture = IaPronosticEngine.analyserCourseAvecBruts(c, instantT0: _t0);
    expect(capture.capturee, isTrue);
    final reference = capture.instantane!;
    final rejeuMemoire =
        IaPronosticEngine.controlerCourseT0(c, reference, mode: ModeControleT0.rejeu);

    // ── 2. Écriture, puis FERMETURE RÉELLE du dépôt.
    final depot = await ouvrir();
    final cycle = CycleT0(depot);
    final r = await cycle.executer(c, instantT0: _t0);
    expect(r.issue, IssueCycleT0.captureEcrite, reason: '★ ${r.diagnostic}');
    await cycle.fermer();

    // ── 3. RÉOUVERTURE par une connexion NEUVE sur le même fichier.
    final depot2 = await ouvrir();
    final cycle2 = CycleT0(depot2);
    final relu = await cycle2.relireReference(reference.cleIdentite);
    expect(relu, isNotNull,
        reason: '★ la référence doit survivre à la fermeture : une base en '
            'mémoire ou un cache aurait disparu ici');

    // ── 4. Paramètres reconstruits DEPUIS LE CONTENU STOCKÉ.
    //      ⚠️ Ce n'est pas une reconstruction depuis l'état courant : la
    //         source est `relu.parametres`, produit par `fromJson` sur le
    //         JSON qui était en base.
    final pRelus = relu!.parametres;
    final pRef = reference.parametres;

    expect(_ecartParametres(pRelus, pRef), lessThan(_kTol),
        reason: '★ les paramètres figés doivent traverser la sérialisation '
            'SANS PERTE : poids effectifs, calibration, min/max/range, ratio, '
            'indicateur de normalisation et motif de sortie');

    // ── 5. Rejeu depuis la référence RELUE.
    final rejeuDisque =
        IaPronosticEngine.controlerCourseT0(c, relu, mode: ModeControleT0.rejeu);

    expect(rejeuDisque.nombrePartants, equals(rejeuMemoire.nombrePartants));
    expect(rejeuDisque.mode, equals(ModeControleT0.rejeu));

    // Bruts + 19 critères, appariés par numéro.
    expect(_ecartBrutsGlobaux(relu, reference), lessThan(_kTol),
        reason: '★ les bruts ET les 19 critères doivent être identiques après '
            'un aller-retour disque');

    // Scores normalisés et rangs, partant par partant.
    var ecartNorm = 0.0;
    for (final s in rejeuMemoire.scores) {
      final n = rejeuDisque.normaliseDe(s.numero);
      expect(n, isNotNull,
          reason: '★ le partant ${s.numero} doit être présent dans les DEUX '
              'contrôles : un partant manquant est un écart, pas un silence');
      final d = (n! - s.scoreNormalise).abs();
      if (d > ecartNorm) ecartNorm = d;

      expect(rejeuDisque.rangDe(s.numero), equals(s.rang),
          reason: '★ le rang du partant ${s.numero} doit être reproduit');
    }
    expect(ecartNorm, lessThan(_kTol),
        reason: '★ les scores normalisés doivent être reproduits à 1e-9');

    // Classement complet : il doit être IDENTIQUE, pas seulement proche.
    expect(rejeuDisque.classement, equals(rejeuMemoire.classement),
        reason: '★ le classement est une donnée discrète : il est égal ou faux');

    // Confiance.
    expect(rejeuDisque.confiance, isNotNull);
    expect((rejeuDisque.confiance! - rejeuMemoire.confiance!).abs(),
        lessThan(_kTol),
        reason: '★ la confiance doit être reproduite depuis la calibration figée');

    // Libellé du rang 1.
    expect(rejeuDisque.libelleRang1, equals(rejeuMemoire.libelleRang1),
        reason: '★ le libellé est discret : égal ou faux');

    // Garde-fou L2-5.3 : en rejeu, l'écart au brut figé doit être NUL.
    expect(rejeuDisque.ecartRejeuBruts, lessThan(_kTol),
        reason: '★ L2-5.3 : le garde-fou doit être satisfait sur un rejeu '
            'issu du disque, comme sur un rejeu en mémoire');
    expect(rejeuDisque.motif, isNull,
        reason: '★ aucun motif de sortie : le contrôle est nominal');

    await cycle2.fermer();
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  OUTIL — APPRENTISSAGE NATUREL PAR LE CHEMIN HISTORIQUE EXISTANT
  //
  //  ⚠️ AUCUNE modification de la descente de gradient, des seuils, des
  //     conditions d'activation ni de l'apprentissage. On appelle seulement
  //     les deux points d'entrée de PRODUCTION, avec un volume représentatif.
  //
  //     Mesuré (É5/T2-T3) : `_apprendreParGradient` sort par
  //     `_apprendreReglesBase` dès que `nbAvecResultat < 10`. Le volume de 12
  //     courses respecte donc la règle historique d'activation, il ne la
  //     contourne pas.
  // ═══════════════════════════════════════════════════════════════════════
  Future<void> apprendreNaturellement({int courses = 12}) async {
    for (var i = 1; i <= courses; i++) {
      final cI = _course(numCourse: i);
      final kI = 'R1C${i}_22112026';
      await IaMemoryService.instance.enregistrerPronostic(
        courseKey: kI,
        course: cI,
        partantsClasses: IaPronosticEngine.analyserCourse(cI),
        scoresCriteresMap: IaPronosticEngine.extraireScoresCriteres(cI),
        confiancePredite: 62.0,
        typePariConseille: 'Simple Gagnant',
      );
      await IaMemoryService.instance.enregistrerResultat(
        courseKey: kI,
        arriveeReelle: const <int>[1, 2, 3],
      );
    }
  }

  /// Les QUATRE niveaux de poids exigés au §2, mesurés séparément.
  ///
  /// ⚠️ On ne suppose JAMAIS que la valeur injectée est la valeur finale :
  ///    la normalisation, les bornes et la projection peuvent la déplacer.
  ///    C'est pourquoi le niveau 3 (effectif résolu) et le niveau 4 (figé dans
  ///    l'instantané) sont mesurés, et non déduits du niveau 2.
  Map<String, double?> niveauxPoidsForme(ZtCourse c) {
    final effectifs =
        IaMemoryService.instance.poids.poidsEffectifsPourDiscipline(c.type);
    return <String, double?>{
      'global': IaMemoryService.instance.poids.forme,
      'discipline': IaMemoryService.instance.poids
          .poidsParDiscipline['trot_attele']?['forme'],
      'effectif': effectifs['forme'],
    };
  }

  // ═══════════════════════════════════════════════════════════════════════
  //  ★ RÉ-ANCRAGE V6 (16/12/2026) — Q3, Q4, Q6 ET LA TABLE DE DISCIPLINE.
  //
  //  ── CE QUI ÉTAIT MESURÉ, ET POURQUOI CE N'EST PLUS MESURABLE ──────────
  //
  //  Q3, Q4 et Q6 exigeaient tous les trois
  //  `poidsParDiscipline.keys contains 'trot_attele'`. Cette table était créée
  //  par `_apprendreParDiscipline()`, SUPPRIMÉ au commit 4c51cf9 (§4 / §3.6-3.7 :
  //  V6 est l'unique estimateur, l'apprentissage par discipline spécialisée est
  //  retiré). Depuis, `poidsParDiscipline` reste VIDE par construction, et
  //  `poidsEffectifsPourDiscipline()` emprunte le repli documenté : les 19 poids
  //  GLOBAUX. Exiger la table reviendrait donc à réclamer la réintroduction du
  //  mécanisme supprimé — ce que la consigne interdit nommément.
  //
  //  ── L'OBJECTIF D'ORIGINE, LUI, EST INTACT ─────────────────────────────
  //
  //  Ces trois tests ne portaient PAS sur la table : ils portaient, selon
  //  leurs propres titres et leurs propres assertions, sur
  //
  //    (Q3) la REPRODUCTIBILITÉ : l'apprentissage postérieur à T₀ ne change
  //         RIEN au rejeu depuis SQLite ; la référence de T₀ reste intacte ;
  //    (Q4) la PERSISTANCE : une mutation des poids courants, sérialisée puis
  //         rechargée par `recharger()`, est bien consommée par le moteur
  //         historique, mais le FIGÉ gagne au rejeu ;
  //    (Q6) l'INTÉGRITÉ : une mutation RÉELLE du disque, suivie du
  //         rechargement EXISTANT, laisse le rejeu inchangé alors que le
  //         calcul courant, lui, bouge.
  //
  //  Chacun de ces objectifs reste mesuré ICI, à l'IDENTIQUE — seul le VECTEUR
  //  de mutation change : la table de discipline inexistante est remplacée par
  //  les poids GLOBAUX, qui sont, dans le contrat V6, l'unique état de poids
  //  réellement appris et réellement servi.
  //
  //  ── CHANGEMENTS DE VECTEUR, EXPLICITÉS ────────────────────────────────
  //
  //  1. `niveauxPoidsForme(c)['discipline']` valait `null` (table vide). Le
  //     niveau 2 devient le niveau que le repli rend EFFECTIVEMENT : on
  //     l'appelle `'servi'` et il valait déjà `'effectif'` par le repli. Pour
  //     que le niveau `'discipline'` ne soit pas une assertion vidée de sens,
  //     on CONSERVE la mesure de son absence — et on l'assert EXPLICITEMENT.
  //  2. La mutation écrite dans le blob porte sur `blob['forme']` (poids
  //     global), seule clé que le contournement du bloc `poidsParDiscipline`
  //     de `fromJson` ne peut pas neutraliser, et seule clé réellement lue par
  //     le moteur via le repli.
  //  3. Le delta mesuré reste strictement celui mesuré avant (0,05 pour Q4,
  //     0,07 pour Q6) : la projection ne déplace pas une valeur déjà dans ses
  //     bornes, ce que l'assertion `closeTo` vérifie à chaque fois.
  //
  //  Aucune assertion n'est affaiblie : les assertions de reproductibilité
  //  (`_kTol` = 1e-9), de non-fuite, de contre-épreuve discriminante et
  //  d'immutabilité de T₀ sont toutes conservées à l'identique, et les
  //  assertions d'ABSENCE de la table sont AJOUTÉES.
  // ═══════════════════════════════════════════════════════════════════════

  // ═══════════════════════════════════════════════════════════════════════
  //  Q3 — L2-5.9 / L2-5.2 : APPRENTISSAGE NATUREL ⇒ REJEU INCHANGÉ.
  //
  //  Les trois affirmations mesurées ici sont distinctes et le restent :
  //    (i)  le moteur HISTORIQUE consomme bien les NOUVEAUX paramètres ;
  //    (ii) le moteur de CONTRÔLE consomme exclusivement les FIGÉS ;
  //    (iii) l'instantané initial est strictement inchangé.
  //
  //  ⚠️ Assertion (i) INDISPENSABLE : sans elle, « le rejeu ne bouge pas »
  //     serait vrai même si l'apprentissage n'avait rien produit. C'est le
  //     préalable du §3 (« ne pas se contenter de constater que deux poids
  //     diffèrent »).
  // ═══════════════════════════════════════════════════════════════════════
  test('Q3 — apprentissage NATUREL : le moteur historique consomme les '
      'nouveaux poids, le contrôle reste sur les FIGÉS', () async {
    final c = _course();

    // ── 1. T₀ : capture de référence AVANT tout apprentissage.
    final capture = IaPronosticEngine.analyserCourseAvecBruts(c, instantT0: _t0);
    expect(capture.capturee, isTrue);
    final reference = capture.instantane!;
    final poidsFigeForme = reference.parametres.poidsEffectifs['forme']!;

    final brutAvantT0 =
        reference.bruts.firstWhere((e) => e.numero == '1').scoreBrut;

    // Écriture + fermeture : la référence vit désormais sur le disque.
    final depot = await ouvrir();
    final cycle = CycleT0(depot);
    await cycle.executer(c, instantT0: _t0);
    await cycle.fermer();

    // ── 2. État AVANT apprentissage, mesuré aux quatre niveaux.
    final avant = niveauxPoidsForme(c);
    expect(IaMemoryService.instance.poids.poidsParDiscipline, isEmpty,
        reason: '★ préalable : aucune table de discipline ne doit encore '
            'exister, sinon on ne mesurerait pas le passage repli → table');

    // ── 3. APPRENTISSAGE NATUREL par le chemin historique.
    await apprendreNaturellement();

    // ── 4. État APRÈS apprentissage, aux quatre niveaux + instantané.
    final apres = niveauxPoidsForme(c);
    final capApres = IaPronosticEngine.analyserCourseAvecBruts(c, instantT0: _t0);
    expect(capApres.capturee, isTrue);
    final figeApres = capApres.instantane!.parametres.poidsEffectifs['forme']!;

    // ★ MESURE DES QUATRE NIVEAUX — valeurs conservées dans les messages.
    final deltaEffectif = (apres['effectif']! - avant['effectif']!).abs();
    final deltaFige = (figeApres - poidsFigeForme).abs();

    // ★ (i) L'APPRENTISSAGE A RÉELLEMENT AGI. — RÉ-ANCRÉ V6 (16/12/2026).
    //
    //      MESURÉ : la table `poidsParDiscipline` N'EST PAS créée. Elle était
    //      alimentée par `_apprendreParDiscipline()`, supprimé au commit
    //      4c51cf9 (§4 : V6 est l'unique estimateur). L'exiger reviendrait à
    //      réclamer la réintroduction d'un mécanisme retiré.
    //
    //      On mesure donc, dans l'ordre :
    //        1. l'ABSENCE de la table — assertion AJOUTÉE, plus forte que la
    //           précédente puisqu'elle interdit la réapparition du mécanisme ;
    //        2. que l'apprentissage a RÉELLEMENT agi sur l'état de poids
    //           RÉELLEMENT servi (`poids.forme` et le niveau effectif) ;
    //        3. que la résolution de discipline reste celle de la production.
    expect(IaMemoryService.instance.poids.poidsParDiscipline, isEmpty,
        reason: '★ (i) §4 — la table de discipline ne doit PAS être créée : '
            '`_apprendreParDiscipline` est supprimé. Mesuré : '
            '${IaMemoryService.instance.poids.poidsParDiscipline}');
    expect(apres['discipline'], isNull,
        reason: '★ (i) conséquence directe de l\'absence de table : le niveau '
            '« discipline » reste nul');
    expect(IaMemoryService.instance.poids.forme, isNot(equals(avant['global'])),
        reason: '★ (i) l\'apprentissage doit avoir MODIFIÉ le poids GLOBAL '
            '« forme » — c\'est, dans le contrat V6, l\'état réellement appris '
            'et réellement servi. Mesure : avant=${avant['global']}, '
            'après=${apres['global']}');
    expect(IaPoidsAdaptatifs.normaliseDiscipline(c.type), equals('trot_attele'),
        reason: '★ (i) la résolution de discipline de production est '
            'inchangée (mesurée, non supposée)');
    expect(deltaEffectif, greaterThan(_kTol),
        reason: '★ (i) PRÉALABLE : le poids EFFECTIF « forme » doit avoir '
            'réellement changé. Mesure : avant=${avant['effectif']}, '
            'après=${apres['effectif']}, delta=$deltaEffectif. '
            'Sans cet écart, Q3 ne démontrerait rien.');
    expect(deltaEffectif.isFinite, isTrue,
        reason: '★ (i) l\'écart doit être FINI (§2)');

    // ★ (ii) LE MOTEUR HISTORIQUE CONSOMME LES NOUVEAUX PARAMÈTRES.
    //        Sans cette assertion, l'apprentissage pourrait être réel sur les
    //        poids et SANS EFFET sur le calcul : « deux poids diffèrent » ne
    //        suffit pas (§3).
    final brutApresApprentissage =
        capApres.instantane!.bruts.firstWhere((e) => e.numero == '1').scoreBrut;
    final deltaBrut = (brutApresApprentissage - brutAvantT0).abs();
    expect(deltaBrut, greaterThan(_kTol),
        reason: '★ (ii) EFFET OBSERVABLE : le score BRUT calculé par le moteur '
            'historique doit changer sous l\'effet des nouveaux poids. '
            'Mesure : avant=$brutAvantT0, après=$brutApresApprentissage, '
            'delta=$deltaBrut.');
    expect(deltaFige, greaterThan(_kTol),
        reason: '★ (ii) une capture faite APRÈS apprentissage doit figer les '
            'NOUVEAUX poids : c\'est ce qui prouve que le chemin historique '
            'les consomme réellement. Mesure : figé avant=$poidsFigeForme, '
            'figé après=$figeApres.');

    // ★ (iii) L'INSTANTANÉ INITIAL EST STRICTEMENT INCHANGÉ.
    expect(reference.parametres.poidsEffectifs['forme'], equals(poidsFigeForme),
        reason: '★ (iii) l\'instantané capturé à T₀ ne doit PAS avoir bougé : '
            'il est immuable par construction');
    expect(reference.parametres.poidsEffectifs['forme'],
        isNot(equals(figeApres)),
        reason: '★ (iii) le figé de T₀ et celui d\'une capture postérieure '
            'doivent bien DIFFÉRER — sinon le scénario ne distingue rien');

    // ── 5. Réouverture, relecture, rejeu : la référence de T₀ est intacte.
    final depot2 = await ouvrir();
    final cycle2 = CycleT0(depot2);
    final relu = await cycle2.relireReference(reference.cleIdentite);
    expect(relu, isNotNull);
    expect(relu!.parametres.poidsEffectifs['forme'], equals(poidsFigeForme),
        reason: '★ la référence RELUE depuis SQLite porte le poids de T₀, '
            'jamais celui d\'après apprentissage');

    final rejeuAvantApprentissage = IaPronosticEngine.controlerCourseT0(
        c, reference, mode: ModeControleT0.rejeu);
    final rejeuApresApprentissage = IaPronosticEngine.controlerCourseT0(
        c, relu, mode: ModeControleT0.rejeu);

    expect(_ecartBrutsGlobaux(relu, reference), lessThan(_kTol),
        reason: '★ l\'apprentissage post-T₀ ne doit pas altérer les bruts figés');

    var ecartNorm = 0.0;
    for (final s in rejeuAvantApprentissage.scores) {
      final n = rejeuApresApprentissage.normaliseDe(s.numero);
      expect(n, isNotNull);
      final d = (n! - s.scoreNormalise).abs();
      if (d > ecartNorm) ecartNorm = d;
    }
    expect(ecartNorm, lessThan(_kTol),
        reason: '★ les normalisés doivent être reproduits à 1e-9 malgré '
            'l\'apprentissage. Mesure : écart max = $ecartNorm');
    expect(rejeuApresApprentissage.classement,
        equals(rejeuAvantApprentissage.classement),
        reason: '★ le classement doit être identique malgré l\'apprentissage');
    expect(
        (rejeuApresApprentissage.confiance! - rejeuAvantApprentissage.confiance!)
            .abs(),
        lessThan(_kTol),
        reason: '★ la confiance vient de la calibration FIGÉE, pas de la '
            'courante');
    expect(rejeuApresApprentissage.libelleRang1,
        equals(rejeuAvantApprentissage.libelleRang1),
        reason: '★ le libellé du rang 1 doit être identique');

    // ── 6. Le contrôle n'a déclenché AUCUNE écriture d'apprentissage.
    final nbApresControle = IaMemoryService.instance.poids.nbMisesAJour;
    IaPronosticEngine.controlerCourseT0(c, relu, mode: ModeControleT0.rejeu);
    expect(IaMemoryService.instance.poids.nbMisesAJour, equals(nbApresControle),
        reason: '★ le moteur de contrôle ne doit déclencher AUCUNE écriture '
            'd\'apprentissage');

    await cycle2.fermer();
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  Q4 — MÉTHODE B : MUTATION CONTRÔLÉE DE `poidsParDiscipline`, sur données
  //       FICTIVES de test uniquement, suivie du rechargement EXISTANT.
  //
  //  ⚠️ Environnement isolé : le disque est le mock SharedPreferences, la base
  //     est un fichier temporaire supprimé au tearDown. Aucune donnée réelle,
  //     aucune modification de `IaMemoryService`.
  //
  //  ⚠️ La clé de discipline n'est PAS supposée : elle est MESURÉE par
  //     `normaliseDiscipline`, puis assertée présente dans le blob.
  // ═══════════════════════════════════════════════════════════════════════
  test('Q4 — mutation du poids global « forme » sur données fictives : le '
      'FIGÉ est consommé, le courant diverge', () async {
    final c = _course();

    // ── 0. RÉ-ANCRAGE V6 (16/12/2026) : le vecteur mutable est le poids
    //      GLOBAL « forme », et non plus `poidsParDiscipline` — table que
    //      `_apprendreParDiscipline` créait avant sa suppression (§4,
    //      commit 4c51cf9). On MESURE l'absence de la table (elle est
    //      désormais interdite) au lieu de supposer sa présence.
    await apprendreNaturellement();
    final cle = IaPoidsAdaptatifs.normaliseDiscipline(c.type);
    expect(cle, equals('trot_attele'), reason: '★ clé MESURÉE, non supposée');
    expect(IaMemoryService.instance.poids.poidsParDiscipline, isEmpty,
        reason: '★ §4 : aucune table de discipline ne doit exister — '
            '`_apprendreParDiscipline` est supprimé');

    // ── 1. Référence T₀ AVANT mutation.
    final capture = IaPronosticEngine.analyserCourseAvecBruts(c, instantT0: _t0);
    expect(capture.capturee, isTrue);
    final reference = capture.instantane!;
    final figeForme = reference.parametres.poidsEffectifs['forme']!;

    final depot = await ouvrir();
    final cycle = CycleT0(depot);
    await cycle.executer(c, instantT0: _t0);
    await cycle.fermer();

    final rejeuReference =
        IaPronosticEngine.controlerCourseT0(c, reference, mode: ModeControleT0.rejeu);

    // ★ RÉ-ANCRAGE V6 (16/12/2026) — LA MUTATION PORTE SUR LE POIDS GLOBAL.
    //
    //   Elle portait sur `poidsParDiscipline[cle]['forme']`, table supprimée
    //   avec `_apprendreParDiscipline` (§4, commit 4c51cf9). Le blob réel ne
    //   la contient plus : `ppd[cle] as Map` lèverait. On mute donc la clé
    //   `forme` de PREMIER NIVEAU — celle que le moteur lit EFFECTIVEMENT via
    //   le repli de `poidsEffectifsPourDiscipline()`, comme le prouve le
    //   niveau « effectif » plus bas.
    //
    //   ⚠️ Le delta injecté reste EXACTEMENT 0,05, et l'assertion `closeTo`
    //   vérifie que la projection ne l'a pas déplacé : le préalable « la
    //   valeur injectée EST la valeur effective » est toujours mesuré.
    final avant = niveauxPoidsForme(c);
    // ★ LOT 22/12/2026 — LA MUTATION DOIT TRAVERSER LA SOURCE CANONIQUE.
    //   Depuis le patch, `ia_poids_v3` n'est plus lu seul : la relecture passe
    //   par `_reconcilierEtatV6` qui RECONSTRUIT les 19 poids depuis θ
    //   (`projectionV6`), exactement comme pour une installation ou une
    //   restauration. Une mutation écrite directement dans `ia_poids_v3` était
    //   donc écrasée (mesuré avant correction : cible 0.15213393022181987,
    //   global 0.10213393022181988 — même valeur qu'avant la mutation).
    //   On mute donc le VECTEUR persisté qui fait autorité : θ.
    //   Le delta injecté reste 0,05, contrôlé par `closeTo` plus bas.
    final prefs = await SharedPreferences.getInstance();
    // θ porteur : le θ courant s'il existe, sinon l'a priori initial.
    final List<double> puis = IaMemoryService.instance.thetaV6 ??
        <double>[
          for (final k in IaMemoryService.criteresV6)
            IaMemoryService.kThetaInitialV6[k]!,
        ];
    // « forme » est le critère d'indice 0 dans `criteresV6`.
    final int iForme = IaMemoryService.criteresV6.indexOf('forme');
    puis[iForme] = puis[iForme] + 0.05;
    // Écriture de θ avec l'enveloppe complète (les champs V1 restent lisibles).
    final String dateIso = DateTime.now().toIso8601String();
    final Map<String, double> poidsApres =
        IaMemoryService.projectionV6(puis);
    // ★ LA VALEUR ATTENDUE EST CELLE QUE LA SOURCE CANONIQUE PRODUIT.
    //   La projection V6 redistribue (somme 1, bornes, budget enrichi) : le
    //   delta brut de 0,05 n'est donc PAS le delta effectif. On calcule
    //   l'attendu ici, indépendamment du rechargement, et on exige que le
    //   rechargement rende EXACTEMENT cette valeur.
    final double cible = poidsApres['forme']!;
    // ★ LOT 22/12/2026 — `niveauxPoidsForme` rend `Map<String, double?>` :
    //   le transtypage `as double?` était redondant (`unnecessary_cast`).
    //   La valeur comparée est STRICTEMENT la même ; seule la redondance
    //   disparaît. L'assertion n'est ni affaiblie ni déplacée.
    expect(cible, greaterThan(avant['global'] ?? 0.0),
        reason: '★ le vecteur muté doit faire MONTER le poids « forme »');
    await prefs.setString(
        'ia_v6_theta_v1',
        jsonEncode(<String, dynamic>{
          'version': 1, 'date': dateIso,
          'criteres': IaMemoryService.criteresV6,
          'theta': puis,
          'ecartType': <double?>[for (final _ in puis) null],
          'penalisation': 1e-2, 'echelle': 10.0,
          'etatV6': <String, dynamic>{
            'schema': 1, 'poids': poidsApres,
            'compteur': IaMemoryService.instance.poids.nbMisesAJour,
            'cadence': dateIso,
          },
        }));
    await IaMemoryService.instance.recharger();

    // ── 3. §2 — VÉRIFICATION DU PRÉALABLE AUX QUATRE NIVEAUX.
    final apres = niveauxPoidsForme(c);
    final capApres = IaPronosticEngine.analyserCourseAvecBruts(c, instantT0: _t0);
    expect(capApres.capturee, isTrue);
    final figeApres = capApres.instantane!.parametres.poidsEffectifs['forme']!;

    // Niveau 1 : ★ RÉ-ANCRAGE V6 — le GLOBAL porte désormais la valeur cible.
    //            (Il ne la portait pas avant : la mutation visait la table de
    //            discipline. C'est le vecteur qui change, pas le préalable
    //            « la valeur injectée EST la valeur persistée ».)
    expect(apres['global'], closeTo(cible, _kTol),
        reason: '★ §2 niveau 1 : le poids GLOBAL rechargé doit porter la valeur '
            'que la projection canonique produit pour θ muté. Mesure : '
            'cible=$cible, global=${apres['global']}');
    expect(cible, isNot(equals(avant['global'])),
        reason: '★ §2 : la valeur injectée doit bien DIFFÉRER de la valeur '
            'initiale, sinon « elle a changé » serait vrai par vacance');

    // Niveau 2 : ★ RÉ-ANCRAGE V6 — la TABLE DE DISCIPLINE est ABSENTE (§4).
    expect(apres['discipline'], isNull,
        reason: '★ §2 niveau 2 : aucune table de discipline ne doit exister — '
            '`_apprendreParDiscipline` est supprimé. Mesuré : '
            '${IaMemoryService.instance.poids.poidsParDiscipline}');

    // Niveau 3 : l'EFFECTIF RÉSOLU reflète le GLOBAL par le REPLI — et la
    //            EST la valeur effective (aucune projection n'a déplacé).
    final deltaEffectif = (apres['effectif']! - avant['effectif']!).abs();
    expect(deltaEffectif.isFinite, isTrue,
        reason: '★ §2 : l\'écart doit être FINI');
    // ★ Le delta effectif est celui que la PROJECTION détermine, pas le delta
    //   brut de θ : la somme des 19 poids est contrainte à 1. On exige donc
    //   l'égalité stricte avec cible - avant, et un écart NON NUL.
    expect(deltaEffectif,
        closeTo((cible - avant['effectif']!).abs(), 1e-12),
        reason: '★ §2 niveau 3 : le poids EFFECTIF doit refléter exactement '
            'l\'écart projeté. Mesure : avant=${avant['effectif']}, '
            'après=${apres['effectif']}, delta=$deltaEffectif');
    expect(deltaEffectif, greaterThan(_kTol),
        reason: '★ §2 : l\'écart effectif doit être réel, pas nul');
    expect((cible - apres['effectif']!).abs(), lessThan(_kTol),
        reason: '★ §2 : « ne pas supposer que la valeur injectée est la '
            'valeur finale effective » — ici elle l\'est, et c\'est MESURÉ, '
            'non supposé');

    // Niveau 4 : une capture postérieure fige la NOUVELLE valeur.
    expect((figeApres - cible).abs(), lessThan(_kTol),
        reason: '★ §2 niveau 4 : le poids FIGÉ d\'une capture postérieure doit '
            'être la valeur effective mutée. Mesure : figé=$figeApres, '
            'cible=$cible');

    // ── 4. Le moteur HISTORIQUE consomme les nouveaux paramètres (effet
    //      observable, pas seulement une différence de poids).
    final brutAvant = reference.bruts.firstWhere((e) => e.numero == '1').scoreBrut;
    final brutApres =
        capApres.instantane!.bruts.firstWhere((e) => e.numero == '1').scoreBrut;
    expect((brutApres - brutAvant).abs(), greaterThan(_kTol),
        reason: '★ §3 : la variation de poids doit produire un EFFET '
            'OBSERVABLE sur le calcul historique. Mesure : avant=$brutAvant, '
            'après=$brutApres');

    // ── 5. Le REJEU depuis SQLite reste identique à 1e-9 : le FIGÉ gagne.
    final depot2 = await ouvrir();
    final cycle2 = CycleT0(depot2);
    final relu = await cycle2.relireReference(reference.cleIdentite);
    expect(relu, isNotNull);
    expect(relu!.parametres.poidsEffectifs['forme'], equals(figeForme),
        reason: '★ la référence relue porte le poids de T₀, jamais la valeur '
            'mutée');

    final rejeuDisque =
        IaPronosticEngine.controlerCourseT0(c, relu, mode: ModeControleT0.rejeu);
    var ecartNorm = 0.0;
    for (final s in rejeuReference.scores) {
      final d = (rejeuDisque.normaliseDe(s.numero)! - s.scoreNormalise).abs();
      if (d > ecartNorm) ecartNorm = d;
    }
    expect(ecartNorm, lessThan(_kTol),
        reason: '★ le rejeu depuis SQLite doit être identique malgré la '
            'mutation des poids courants');
    expect(rejeuDisque.classement, equals(rejeuReference.classement));
    expect((rejeuDisque.confiance! - rejeuReference.confiance!).abs(),
        lessThan(_kTol));
    expect(rejeuDisque.libelleRang1, equals(rejeuReference.libelleRang1));

    // ── 6. CONTRE-ÉPREUVE DISCRIMINANTE : une capture faite avec les poids
    //      COURANTS doit DIVERGER. Sans cela, Q4 serait vrai même si le code
    //      lisait les paramètres courants.
    final rejeuCourant = IaPronosticEngine.controlerCourseT0(
        c, capApres.instantane!, mode: ModeControleT0.rejeu);
    var ecartCourantVsFige = 0.0;
    for (final s in rejeuReference.scores) {
      final d = (rejeuCourant.normaliseDe(s.numero)! - s.scoreNormalise).abs();
      if (d > ecartCourantVsFige) ecartCourantVsFige = d;
    }
    expect(ecartCourantVsFige, greaterThan(_kTol),
        reason: '★ CONTRE-ÉPREUVE : les paramètres COURANTS doivent produire '
            'un résultat DIFFÉRENT. Si les deux concordaient, rien ne '
            'distinguerait figé et courant et Q4 ne prouverait rien. '
            'Mesure : écart = $ecartCourantVsFige');

    await cycle2.fermer();
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  Q5 — L2-5.2 : la chaîne complète (cycle + relecture) n'écrit AUCUNE clé
  //       de préférence. Le harnais É2/T9b couvre la SEULE persistance ; Q5
  //       couvre le cycle entier, relecture comprise.
  // ═══════════════════════════════════════════════════════════════════════
  test('Q5 — la chaîne complète (cycle + relecture) n\'écrit AUCUNE clé de '
      'préférence', () async {
    SharedPreferences.setMockInitialValues(<String, Object>{
      'ia_poids_v3': '{"forme":0.0813,"nbMisesAJour":347}',
      'ia_seuils_v1': '{"simpleGagnant":0.6180339}',
      'calibrationScore': '1.3741',
    });

    final prefsAvant = await SharedPreferences.getInstance();
    final empreinteAvant = <String, Object?>{
      for (final k in prefsAvant.getKeys()) k: prefsAvant.get(k),
    };
    expect(empreinteAvant['ia_poids_v3'], isNotNull,
        reason: '★ préalable : la clé doit exister AVANT, sinon « inchangée » '
            'serait vrai par vacance');

    final c = _course();
    final depot = await ouvrir();
    final cycle = CycleT0(depot);
    final r = await cycle.executer(c, instantT0: _t0);
    expect(r.issue, IssueCycleT0.captureEcrite, reason: '★ ${r.diagnostic}');

    // La RELECTURE aussi, puisque c'est le second maillon de la chaîne.
    final relu = await cycle.relireReference(r.instantane!.cleIdentite);
    expect(relu, isNotNull);
    await cycle.fermer();

    final prefsApres = await SharedPreferences.getInstance();
    final empreinteApres = <String, Object?>{
      for (final k in prefsApres.getKeys()) k: prefsApres.get(k),
    };

    // ⚠️ Comparaison par CONTENU, jamais par identité objet (§4).
    expect(empreinteApres.keys.toSet().difference(empreinteAvant.keys.toSet()),
        isEmpty,
        reason: '★ aucune clé de préférence ne doit APPARAÎTRE');
    expect(empreinteAvant.keys.toSet().difference(empreinteApres.keys.toSet()),
        isEmpty,
        reason: '★ aucune clé de préférence ne doit DISPARAÎTRE');
    for (final k in empreinteAvant.keys) {
      expect(empreinteApres[k], equals(empreinteAvant[k]),
          reason: '★ la préférence « $k » a été MODIFIÉE : c\'est exactement '
              'la contamination que l\'instantané ne doit pas produire');
    }
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  Q6 — MUTATION RÉELLE DE L'ÉTAT COURANT APRÈS T₀ ⇒ REJEU INCHANGÉ.
  //
  //  Q4 oppose FIGÉ et COURANT par un override. Q6 oppose FIGÉ et COURANT par
  //  une mutation du disque suivie du rechargement EXISTANT : c'est le
  //  scénario de l'application réelle (restauration de sauvegarde, apprentissage
  //  qui progresse), et non un chemin de test.
  // ═══════════════════════════════════════════════════════════════════════
  test('Q6 — mutation RÉELLE des poids courants après T₀ : le rejeu depuis '
      'SQLite ne bouge pas, le moteur historique si', () async {
    final c = _course();

    // ★ RÉ-ANCRAGE V6 (16/12/2026) : plus de table de discipline à obtenir.
    //   `_apprendreParDiscipline` est supprimé (§4) ; la clé canonique n'est
    //   plus qu'une MESURE de la résolution de production, conservée pour
    //   attester que le vecteur muté (le global) est bien celui que cette
    //   discipline résout par le REPLI.
    await apprendreNaturellement();
    final cle = IaPoidsAdaptatifs.normaliseDiscipline(c.type);
    expect(cle, equals('trot_attele'), reason: '★ clé MESURÉE, non supposée');
    expect(IaMemoryService.instance.poids.poidsParDiscipline, isEmpty,
        reason: '★ §4 : aucune table de discipline ne doit exister');

    // ── Référence T₀, puis écriture et fermeture.
    final capture = IaPronosticEngine.analyserCourseAvecBruts(c, instantT0: _t0);
    expect(capture.capturee, isTrue);
    final reference = capture.instantane!;
    final figeForme = reference.parametres.poidsEffectifs['forme']!;
    final brutFige = reference.bruts.firstWhere((e) => e.numero == '1').scoreBrut;

    final depot = await ouvrir();
    final cycle = CycleT0(depot);
    await cycle.executer(c, instantT0: _t0);
    await cycle.fermer();

    final rejeuAvant =
        IaPronosticEngine.controlerCourseT0(c, reference, mode: ModeControleT0.rejeu);

    // ★ RÉ-ANCRAGE V6 (16/12/2026) — LA MUTATION RÉELLE PORTE SUR LE GLOBAL.
    //
    //   Elle portait sur `poidsParDiscipline[cle]`, table supprimée avec
    //   `_apprendreParDiscipline` (§4, commit 4c51cf9) : le blob réel ne la
    //   contient plus. On mute la clé `forme` de PREMIER NIVEAU, celle que le
    //   moteur lit effectivement par le repli de `poidsEffectifsPourDiscipline`.
    //   Le delta injecté reste EXACTEMENT 0,07, contrôlé par `closeTo`.
    final avant = niveauxPoidsForme(c);
    // ★ LOT 22/12/2026 — MÊME CAUSE QUE Q4 : la relecture de `ia_poids_v3`
    //   passe par la source canonique θ. On mute donc θ, seul vecteur qui
    //   fait autorité depuis la projection V6 (delta inchangé : 0,07).
    final prefsMutation = await SharedPreferences.getInstance();
    final List<double> puis = IaMemoryService.instance.thetaV6 ??
        <double>[
          for (final k in IaMemoryService.criteresV6)
            IaMemoryService.kThetaInitialV6[k]!,
        ];
    final int iForme6 = IaMemoryService.criteresV6.indexOf('forme');
    puis[iForme6] = puis[iForme6] + 0.07;
    final String dateIso6 = DateTime.now().toIso8601String();
    final Map<String, double> poidsApres6 =
        IaMemoryService.projectionV6(puis);
    // ★ Même règle que Q4 : l'attendu est ce que la PROJECTION produit pour θ
    //   muté, jamais le delta brut de θ (la somme des 19 poids vaut 1).
    final double cible6 = poidsApres6['forme']!;
    await prefsMutation.setString(
        'ia_v6_theta_v1',
        jsonEncode(<String, dynamic>{
          'version': 1, 'date': dateIso6,
          'criteres': IaMemoryService.criteresV6,
          'theta': puis,
          'ecartType': <double?>[for (final _ in puis) null],
          'penalisation': 1e-2, 'echelle': 10.0,
          'etatV6': <String, dynamic>{
            'schema': 1, 'poids': poidsApres6,
            'compteur': IaMemoryService.instance.poids.nbMisesAJour,
            'cadence': dateIso6,
          },
        }));
    await IaMemoryService.instance.recharger();
    expect(IaMemoryService.instance.poids.poidsParDiscipline, isEmpty,
        reason: '★ §4 : la mutation ne doit pas ressusciter de table de '
            'discipline — `_apprendreParDiscipline` est supprimé');

    // ── §2 : le préalable est VÉRIFIÉ, pas supposé.
    final apres = niveauxPoidsForme(c);
    final deltaEffectif = (apres['effectif']! - avant['effectif']!).abs();
    expect(deltaEffectif.isFinite, isTrue,
        reason: '★ §2 : l\'écart doit être FINI');
    expect(deltaEffectif,
        closeTo((cible6 - avant['effectif']!).abs(), 1e-12),
        reason: '★ §2 : l\'état COURANT doit avoir RÉELLEMENT changé au niveau '
            'EFFECTIF, du montant que la projection détermine. Mesure : '
            'avant=${avant['effectif']}, après=${apres['effectif']}, '
            'delta=$deltaEffectif, attendu=${(cible6 - avant['effectif']!).abs()}');
    expect(apres['global'], closeTo(cible6, _kTol),
        reason: '★ le poids GLOBAL rechargé doit être celui de θ muté');
    expect(deltaEffectif, greaterThan(_kTol),
        reason: '★ §2 : écart supérieur à la tolérance');

    // ── Le moteur HISTORIQUE, lui, voit le changement (effet observable).
    final capApres = IaPronosticEngine.analyserCourseAvecBruts(c, instantT0: _t0);
    final brutApres =
        capApres.instantane!.bruts.firstWhere((e) => e.numero == '1').scoreBrut;
    expect((brutApres - brutFige).abs(), greaterThan(_kTol),
        reason: '★ §3 : l\'évolution des paramètres courants doit produire un '
            'effet OBSERVABLE sur le calcul historique. Mesure : '
            'figé=$brutFige, après mutation=$brutApres');

    // ── Réouverture, relecture, rejeu : le FIGÉ gagne.
    final depot2 = await ouvrir();
    final cycle2 = CycleT0(depot2);
    final relu = await cycle2.relireReference(reference.cleIdentite);
    expect(relu, isNotNull);
    expect(relu!.parametres.poidsEffectifs['forme'], equals(figeForme),
        reason: '★ le figé relu doit être celui de T₀, pas celui d\'après '
            'mutation');

    final rejeuApres =
        IaPronosticEngine.controlerCourseT0(c, relu, mode: ModeControleT0.rejeu);
    var ecartNorm = 0.0;
    for (final s in rejeuAvant.scores) {
      final d = (rejeuApres.normaliseDe(s.numero)! - s.scoreNormalise).abs();
      if (d > ecartNorm) ecartNorm = d;
    }
    expect(ecartNorm, lessThan(_kTol),
        reason: '★ le rejeu doit être IDENTIQUE malgré la mutation : s\'il '
            'bougeait, c\'est qu\'il lirait `IaMemoryService.instance.poids`. '
            'Mesure : écart max = $ecartNorm');
    expect(rejeuApres.classement, equals(rejeuAvant.classement));
    expect((rejeuApres.confiance! - rejeuAvant.confiance!).abs(), lessThan(_kTol));
    expect(rejeuApres.libelleRang1, equals(rejeuAvant.libelleRang1));

    await cycle2.fermer();
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  Q7 — L2-5.2 : RECENSEMENT DES ÉCRIVAINS DE `ia_poids_v3`.
  //
  //  Mesuré par analyse statique du dépôt (voir le rapport) : UN SEUL point
  //  d'écriture, `ia_memory_service.dart:3228` dans `_save()`. Les autres
  //  occurrences en production sont des LECTURES ou des listes de clés.
  //
  //  Ce test mesure la conséquence OBSERVABLE de ce recensement : le moteur de
  //  contrôle, exercé sur les deux modes, ne modifie pas la clé.
  // ═══════════════════════════════════════════════════════════════════════
  test('Q7 — le moteur de contrôle n\'écrit jamais ia_poids_v3 (rejeu ET '
      'actualisation)', () async {
    const blobInitial =
        '{"forme":0.0813,"mouvCote":0.0436,"nbMisesAJour":347}';
    SharedPreferences.setMockInitialValues(<String, Object>{
      'ia_poids_v3': blobInitial,
      'ia_seuils_v1': '{"simpleGagnant":0.6180339}',
    });

    final c = _course();
    final capture = IaPronosticEngine.analyserCourseAvecBruts(c, instantT0: _t0);
    expect(capture.capturee, isTrue);
    final reference = capture.instantane!;

    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString('ia_poids_v3'), equals(blobInitial));

    // Les DEUX modes, séparément : ce sont deux chemins distincts.
    IaPronosticEngine.controlerCourseT0(c, reference,
        mode: ModeControleT0.rejeu);
    IaPronosticEngine.controlerCourseT0(c, reference,
        mode: ModeControleT0.actualisation,
        instantReference: c.heureDateTime.subtract(const Duration(minutes: 15)));

    final prefsApres = await SharedPreferences.getInstance();
    expect(prefsApres.getString('ia_poids_v3'), equals(blobInitial),
        reason: '★ le contrôle ne doit pas réécrire `ia_poids_v3` : c\'est la '
            'formulation littérale de L2-5.2 pour le moteur de contrôle');
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  Q8 — L2-5.13 + ARB-51 : dans la MÊME exécution, le rejeu ne consulte
  //       AUCUNE preuve de mouvement, et l'actualisation déclare séparément
  //       l'admissibilité. La cohérence des deux modes est établie ici, sur
  //       un état où un mouvement EXISTE réellement.
  // ═══════════════════════════════════════════════════════════════════════
  test('Q8 — avec un mouvement RÉEL en cache : rejeu inchangé, actualisation '
      'déclarée séparément', () async {
    final c = _course();
    final capture = IaPronosticEngine.analyserCourseAvecBruts(c, instantT0: _t0);
    expect(capture.capturee, isTrue);
    final reference = capture.instantane!;

    final rejeuSansMouvement =
        IaPronosticEngine.controlerCourseT0(c, reference, mode: ModeControleT0.rejeu);

    // Injection d'un mouvement par le mécanisme EXISTANT du service.
    final cle = _cleCourse(c);
    final depart = c.heureDateTime;
    // ⚠️ Ne pas ajouter `await` : `chargerMouvementsDepuisMapIsolate` rend
    //    `void` (mesuré : cote_tracker_service.dart:434). Un `await` sur un
    //    `void` est une erreur de compilation, pas une précaution.
    CoteTrackerService.instance.chargerMouvementsDepuisMapIsolate(
      <String, List<Map<String, dynamic>>>{
        cle: <Map<String, dynamic>>[
          // ⚠️ SEPTIMÈME ERREUR DE MON PROPRE HARNAIS, MESURÉE ET CONSERVÉE.
          //    J'avais sérialisé les horodatages en ISO8601. Le désérialiseur
          //    de production lit des EPOCH MILLISECONDES :
          //        DateTime.fromMillisecondsSinceEpoch(
          //            (m['premierSnap'] as num?)?.toInt() ?? 0)
          //    Une chaîne ISO faisait lever `as num?` DANS le `try` du
          //    service, qui ignore l'entrée (« Une entrée illisible ne doit
          //    pas annuler l'import des autres »). Le mouvement n'existait donc
          //    jamais, et mon assertion `scoreCritereR != null` — écrite comme
          //    PRÉALABLE — l'a correctement détecté au lieu de laisser passer
          //    un test creux.
          //    ⇒ format RÉEL : millisecondes depuis l'époque.
          <String, dynamic>{
            'numero': '1',
            'coteDebut': 10.0,
            'coteCourante': 3.0,
            'variationPct': -70.0,
            'premierSnap': depart
                .subtract(const Duration(minutes: 25))
                .millisecondsSinceEpoch,
            'dernierSnap': depart
                .subtract(const Duration(minutes: 20))
                .millisecondsSinceEpoch,
            'nbSnapshots': 4,
          },
        ],
      },
    );

    // Preuve que le mouvement EXISTE et est lu par le mécanisme historique.
    expect(CoteTrackerService.instance.scoreCritereR(cle, '1'), isNotNull,
        reason: '★ préalable : le mouvement doit être réellement présent dans '
            'le service, sinon Q8 ne mesurerait que du vide');

    final rejeuAvecMouvement =
        IaPronosticEngine.controlerCourseT0(c, reference, mode: ModeControleT0.rejeu);

    expect(rejeuAvecMouvement.admissibiliteRDe('1'), isNull,
        reason: '★ en REJEU, aucune admissibilité n\'est déclarée');
    var ecartNorm = 0.0;
    for (final s in rejeuSansMouvement.scores) {
      final d = (rejeuAvecMouvement.normaliseDe(s.numero)! - s.scoreNormalise)
          .abs();
      if (d > ecartNorm) ecartNorm = d;
    }
    expect(ecartNorm, lessThan(_kTol),
        reason: '★ le rejeu ne consulte AUCUNE preuve de mouvement : un '
            'mouvement apparu après T₀ ne doit rien changer. Mesure : '
            'écart max = $ecartNorm');

    // En actualisation, l'admissibilité est DÉCLARÉE.
    final actualisation = IaPronosticEngine.controlerCourseT0(c, reference,
        mode: ModeControleT0.actualisation,
        instantReference: depart.subtract(const Duration(minutes: 15)));
    final adm = actualisation.admissibiliteRDe('1');
    expect(adm, isNotNull,
        reason: '★ en ACTUALISATION, l\'admissibilité doit être déclarée');
    expect(adm!.estAdmissible, isTrue,
        reason: '★ le mouvement (acquis à T−20, avant le verrou T−10) doit '
            'être ADMISSIBLE. Motif : ${adm.motif}');
    expect(adm.score, equals(
        CoteTrackerService.instance.scoreCritereR(cle, '1')),
        reason: '★ le score retenu est LU sur `scoreIA`, jamais recalculé');

    await CoteTrackerService.instance.viderCachePourResetComplet();
  });
}
