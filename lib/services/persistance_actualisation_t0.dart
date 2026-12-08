// ═══════════════════════════════════════════════════════════════════════════
//  CHANTIER 56 / LOT 2 / É5 — L2-5.13 (état B)
//  PERSISTANCE DU PRONOSTIC IA + PMU ACTUALISÉ — `c56_actualisation`
//
//  ── LE DÉFAUT MESURÉ QUE CE FICHIER CORRIGE ──────────────────────────────
//
//  `[MESURÉ]` avant ce tour :
//
//      grep -rn "c56_actualisation" lib/services/
//        →  UNE seule occurrence, dans `cycle_t0.dart`, et c'est un
//           COMMENTAIRE qui dit « c56_actualisation n'est pas écrite ici ».
//
//  Autrement dit : l'état B — le pronostic IA + PMU, celui qui évolue jusqu'à
//  T−10 — n'était écrit PAR AUCUN code de production. Seul l'état A
//  (`c56_pronostic_initial`, immuable dès T₀) existait en base.
//
//  Conséquence, et c'est exactement ce que le §2 du cahier des charges
//  désigne : conserver A ne démontre RIEN du verrouillage de B. Un verrou
//  posé sur une ligne qui n'existe pas ne protège rien ; il donne seulement
//  l'illusion d'un dispositif complet.
//
//  ── DISTINCTION A / B, PORTÉE PAR LES TABLES ─────────────────────────────
//
//      A  `c56_pronostic_initial` + `c56_score_brut` + `c56_score_normalise`
//         + `c56_parametre_fige` : produit à T₀, JAMAIS réécrit. Le refus de
//         réécriture est porté par les contraintes (`UNIQUE (cle_identite)`,
//         `UNIQUE (empreinte)`), pas par la discipline de l'appelant.
//
//      B  `c56_actualisation` : produit entre T₀ et T−10, avec les MÊMES
//         paramètres figés que A et les données factuelles admissibles à
//         l'instant de référence. C'est CET état que le verrou T−10 protège.
//
//  ── CE QUE CE SERVICE FAIT, ET RIEN DE PLUS ──────────────────────────────
//
//    • il RELIT A (jamais ne le recalcule, jamais ne le réécrit) ;
//    • il recalcule B par le CŒUR UNIQUE du moteur :
//      `IaPronosticEngine.controlerCourseT0(mode: actualisation)`. Aucune
//      formule n'est reproduite, aucun barème n'est recopié ;
//    • il écrit B, lié par clé étrangère à `id_pronostic_initial` ;
//    • il RELIT B après écriture et le CONFRONTE à ce qu'il a produit.
//
//  ── LES TROIS REFUS, ET POURQUOI ILS SONT NÉCESSAIRES ────────────────────
//
//    1. ANTIDATATION — un instant de référence antérieur à `instant_t0` de
//       A n'a aucun sens : ce serait calculer une actualisation AVANT le
//       pronostic initial qu'elle actualise.
//
//    2. APRÈS VERROU — dès que l'instant de référence atteint T−10 (égalité
//       comprise, conformément à `etatVerrouA`), ou dès qu'une ligne de
//       `c56_verrou` existe, l'écriture est REFUSÉE. C'est la protection
//       structurelle contre l'actualisation tardive : elle ne dépend pas de
//       l'honnêteté de l'appelant.
//
//       ★ C'est aussi ce qui interdit de « fabriquer un pronostic actualisé
//         rétroactivement ». Une tentative d'écriture à 15 h 28 pour une
//         course dont T−10 valait 15 h 20 est refusée par la BORNE, pas par
//         la bonne volonté du code appelant.
//
//    3. DIVERGENCE — si une actualisation de MÊME instant de référence existe
//       déjà avec un contenu différent, rien n'est écrasé : le premier
//       l'emporte, et l'écart est signalé.
//
//  ⚠️ PROTECTIONS ABSOLUES : fichier ADDITIF. Aucune formule, aucun poids
//     (Σ = 1,26), aucun seuil, aucun des 19 critères, ni la fenêtre de R
//     (30 min), ni β = 1, ni λ = 0, ni `kPurgeE1CActivee`, ni
//     `_maxPronostics`, ni `_maxPronosticsAge` n'est touché.
// ═══════════════════════════════════════════════════════════════════════════

import 'dart:convert';

import 'package:crypto/crypto.dart' show sha256;

import '../data/connaissances/_adapters/depot_sqlite.dart';
import '../data/connaissances/_adapters/schema_v6_c56.dart'
    show kCleVersionDansContenu;
import '../models/zt_models.dart';
import 'ia_pronostic_engine.dart';
import 'instantane_t0.dart';
import 'lecture_externe_t0.dart' show kFenetreVerrouillageT10;
import 'persistance_t0.dart' show PersistanceT0;
import 'raccordement_t10.dart' show kAnneeSentinelleDepart;

/// Version de format du contenu d'ACTUALISATION.
///
/// ⚠️ DISTINCTE de `kVersionContenuV1` (`'t0-v1'`), et ce n'est pas un
///    détail : une ligne de `c56_actualisation` ne porte PAS un instantané
///    T₀. Prétendre le contraire ferait croire à un lecteur qu'il peut la
///    décoder avec le décodeur d'instantané. Le format est donc nommé.
const String kVersionContenuActualisation = 'act-v1';

/// Issue d'une tentative de persistance de l'état B.
enum IssueActualisation {
  /// La ligne a été ÉCRITE par cet appel, puis RELUE et confrontée.
  ecrite,

  /// Une actualisation de même instant de référence existait déjà, de
  /// contenu IDENTIQUE. Rien n'a été écrit — ce n'est pas un échec.
  dejaPresente,

  /// Même instant de référence, contenu DIFFÉRENT : le premier est conservé,
  /// la seconde est refusée. Immuabilité de l'écrit déjà posé.
  divergenceConservee,

  /// Aucune référence T₀ : il n'y a rien à actualiser, et aucune référence
  /// n'est inventée.
  sansReferenceT0,

  /// Heure de départ inexploitable (sentinelle) : aucune borne T−10 ne peut
  /// être calculée, donc aucune actualisation ne peut être déclarée
  /// admissible.
  departIndetermine,

  /// T−10 atteint ou franchi, ou verrou déjà posé : REFUS. C'est le refus
  /// qui protège le pronostic verrouillé.
  apresVerrou,

  /// Instant de référence antérieur à `instant_t0` : REFUS.
  antidatee,

  /// L'écriture était due mais n'a pas abouti. Rien n'est annoncé comme écrit.
  echecEcriture,
}

/// Compte rendu d'une tentative d'actualisation, pour UNE course.
class ResultatActualisation {
  const ResultatActualisation({
    required this.issue,
    required this.cleIdentite,
    this.idActualisation,
    this.idPronosticInitial,
    this.instantReference,
    this.instantT0,
    this.cibleT10,
    this.controle,
    this.contenuRelu,
    this.champEvolue = false,
    this.diagnostic,
  });

  final IssueActualisation issue;

  /// Identité canonique de la course (« date + réunion + course »).
  final String cleIdentite;

  /// Clé primaire de la ligne de `c56_actualisation` effectivement écrite ou
  /// relue. `null` si aucune ligne n'existe à l'issue de l'appel.
  final String? idActualisation;

  /// Clé étrangère : c'est ELLE qui rattache B à son A. Sans elle, l'état
  /// actualisé serait un orphelin, et le verrou ne le protégerait pas.
  final String? idPronosticInitial;

  /// Instant de RÉFÉRENCE du calcul (ARB-52, instant n° 2).
  final DateTime? instantReference;

  /// Instant de production de A (ARB-52, instant n° 1), lu sur l'instantané.
  final DateTime? instantT0;

  /// `heureDepart − 10 min` : la borne du verrou.
  final DateTime? cibleT10;

  /// Contrôle RÉELLEMENT produit par le moteur, en mode actualisation.
  final ResultatControleT0? controle;

  /// Contenu tel que RELU depuis la base après écriture. Sa présence est la
  /// seule preuve que la ligne existe réellement.
  final Map<String, Object?>? contenuRelu;

  /// Vrai si l'état B diffère de l'état A — scores normalisés ou classement.
  final bool champEvolue;

  /// Diagnostic lisible. Jamais vide sur un refus.
  final String? diagnostic;

  bool get aEcrit => issue == IssueActualisation.ecrite;

  /// Vrai si l'état B existe en base à l'issue de cet appel, qu'il vienne de
  /// cet appel ou d'un précédent.
  bool get etatBPresent =>
      issue == IssueActualisation.ecrite ||
      issue == IssueActualisation.dejaPresente;

  bool get refuse => issue == IssueActualisation.apresVerrou ||
      issue == IssueActualisation.antidatee;

  bool get defautTechnique => issue == IssueActualisation.echecEcriture;

  /// Classement de l'état B tel qu'il a été calculé, du rang 1 au dernier.
  List<String> get classement =>
      controle?.classement ?? const <String>[];

  double? normaliseDe(String numero) => controle?.normaliseDe(numero);
  int? rangDe(String numero) => controle?.rangDe(numero);

  @override
  String toString() => 'ResultatActualisation(${issue.name}, '
      'cle=$cleIdentite, id=${idActualisation ?? "—"}, '
      'evolue=$champEvolue, n=${controle?.nombrePartants ?? 0})';
}

/// Persiste l'état B — le pronostic IA + PMU actualisé, jusqu'à T−10.
class PersistanceActualisationT0 {
  PersistanceActualisationT0(this.depot) : _persistance = PersistanceT0(depot);

  final DepotSqlite depot;
  final PersistanceT0 _persistance;

  /// Relit A et produit/écrit B pour l'instant de référence fourni.
  ///
  /// [instantReference] est l'instant de RÉFÉRENCE du calcul (le temps du
  /// marché), distinct de l'instant de persistance `cree_le` (ARB-52). Il est
  /// FOURNI par l'appelant pour que la contre-épreuve puisse se placer avant
  /// T−10 sans attendre ; l'appelant de production, lui, ne fournit que
  /// l'horloge.
  ///
  /// ⚠️ Fournir un instant de référence ne permet PAS d'antidater un contenu :
  ///    l'admissibilité du critère R est jugée sur `dernierSnap` des preuves
  ///    contre la borne T−10 ABSOLUE, jamais contre `instantReference`
  ///    (`selectionnerMouvementAdmissibleR`). Un mouvement postérieur à T−10
  ///    reste exclu quel que soit l'instant fourni.
  Future<ResultatActualisation> enregistrer({
    required String cleIdentite,
    required ZtCourse course,
    required DateTime instantReference,
  }) async {
    // ── 0. L'identité canonique ? Sans elle, rien n'est désignable.
    if (cleIdentite.isEmpty) {
      return const ResultatActualisation(
        issue: IssueActualisation.sansReferenceT0,
        cleIdentite: '',
        diagnostic: 'identité canonique vide : aucune course ne peut être '
            'désignée, aucune ligne n\'est écrite.',
      );
    }

    // ── 1. A existe-t-il ? On le RELIT, on ne le recalcule pas.
    final String? idPi = await _lireIdPronosticInitial(cleIdentite);
    if (idPi == null) {
      return ResultatActualisation(
        issue: IssueActualisation.sansReferenceT0,
        cleIdentite: cleIdentite,
        instantReference: instantReference,
        diagnostic: 'aucune référence T₀ pour « $cleIdentite » : il n\'y a '
            'rien à actualiser. Aucune ligne n\'est créée, aucune référence '
            'n\'est inventée.',
      );
    }

    // ── 2. Borne T−10. Départ inexploitable ⇒ aucune borne, donc aucun refus
    //    calculable : on le DIT, on n'invente pas une heure.
    final DateTime? depart = _departFiable(course);
    if (depart == null) {
      return ResultatActualisation(
        issue: IssueActualisation.departIndetermine,
        cleIdentite: cleIdentite,
        idPronosticInitial: idPi,
        instantReference: instantReference,
        diagnostic: 'heure de départ inexploitable (sentinelle '
            '$kAnneeSentinelleDepart) : aucune borne T−10 calculable, donc '
            'aucune actualisation ne peut être déclarée admissible.',
      );
    }
    final DateTime cible = depart.subtract(kFenetreVerrouillageT10);

    // ── 3. REFUS SI T−10 EST ATTEINT — égalité comprise, comme `etatVerrouA`.
    if (!instantReference.isBefore(cible)) {
      return ResultatActualisation(
        issue: IssueActualisation.apresVerrou,
        cleIdentite: cleIdentite,
        idPronosticInitial: idPi,
        instantReference: instantReference,
        cibleT10: cible,
        diagnostic: 'REFUS : T−10 « ${cible.toUtc().toIso8601String()} » est '
            'atteint ou franchi (référence '
            '« ${instantReference.toUtc().toIso8601String()} »). L\'état B ne '
            's\'actualise plus : c\'est la borne du contrat, et elle est '
            'antérieure ou égale à l\'instant demandé. Aucun contenu n\'est '
            'fabriqué rétroactivement.',
      );
    }

    // ── 4. REFUS SI UN VERROU EXISTE DÉJÀ. La borne seule ne suffit pas : un
    //    verrou posé pour une AUTRE cible (départ reporté) reste opposable.
    if (await _verrouExiste(idPi)) {
      return ResultatActualisation(
        issue: IssueActualisation.apresVerrou,
        cleIdentite: cleIdentite,
        idPronosticInitial: idPi,
        instantReference: instantReference,
        cibleT10: cible,
        diagnostic: 'REFUS : un verrou T−10 existe déjà pour le pronostic '
            'initial « $idPi ». Son instant d\'origine est conservé ; '
            'l\'actualisation ne le réécrit pas.',
      );
    }

    // ── 5. Relecture INTÉGRALE de A (scores bruts, normalisés, paramètres).
    final InstantaneT0? a = await _persistance.relire(cleIdentite);
    if (a == null) {
      // A existait en identité mais n'est pas relisible : anomalie, pas succès.
      return ResultatActualisation(
        issue: IssueActualisation.echecEcriture,
        cleIdentite: cleIdentite,
        idPronosticInitial: idPi,
        instantReference: instantReference,
        cibleT10: cible,
        diagnostic: 'la référence T₀ « $idPi » est déclarée par '
            '`c56_pronostic_initial` mais INTROUVABLE à la relecture. '
            'Aucune actualisation n\'est produite sur une base incohérente.',
      );
    }

    // ── 6. REFUS SI ANTIDATÉ : on n'actualise pas avant le pronostic initial.
    if (instantReference.isBefore(a.instantT0)) {
      return ResultatActualisation(
        issue: IssueActualisation.antidatee,
        cleIdentite: cleIdentite,
        idPronosticInitial: idPi,
        instantReference: instantReference,
        instantT0: a.instantT0,
        cibleT10: cible,
        diagnostic: 'REFUS : instant de référence '
            '« ${instantReference.toUtc().toIso8601String()} » ANTÉRIEUR à '
            'T₀ « ${a.instantT0.toUtc().toIso8601String()} ». Une '
            'actualisation ne précède pas le pronostic qu\'elle actualise.',
      );
    }

    // ── 7. CALCUL DE B PAR LE CŒUR UNIQUE. Mode `actualisation` : paramètres
    //    figés de A, normalisation recalculée, critère R jugé par ARB-51 sur
    //    les preuves temporelles.
    final ResultatControleT0 controle;
    try {
      controle = IaPronosticEngine.controlerCourseT0(
        course,
        a,
        mode: ModeControleT0.actualisation,
        instantReference: instantReference,
      );
    } catch (e) {
      return ResultatActualisation(
        issue: IssueActualisation.echecEcriture,
        cleIdentite: cleIdentite,
        idPronosticInitial: idPi,
        instantReference: instantReference,
        instantT0: a.instantT0,
        cibleT10: cible,
        diagnostic: 'le moteur a refusé de produire l\'actualisation : $e',
      );
    }

    if (controle.scores.isEmpty) {
      return ResultatActualisation(
        issue: IssueActualisation.echecEcriture,
        cleIdentite: cleIdentite,
        idPronosticInitial: idPi,
        instantReference: instantReference,
        instantT0: a.instantT0,
        cibleT10: cible,
        controle: controle,
        diagnostic: 'contrôle sans aucun score (motif : '
            '« ${controle.motif ?? "non précisé"} ») : rien n\'est écrit. '
            'Un état B vide ne protégerait aucun classement.',
      );
    }

    // ── 8. L'ÉTAT B DIFFÈRE-T-IL DE A ? Mesuré, jamais supposé.
    final bool evolue = _champAEvolue(a, controle);

    // ── 9. Contenu sérialisé, preuves temporelles comprises.
    final String instantIso = instantReference.toUtc().toIso8601String();
    final String idActualisation = _idActualisation(idPi, instantIso);
    final Map<String, Object?> contenu = _construireContenu(
      cleIdentite: cleIdentite,
      idPi: idPi,
      a: a,
      controle: controle,
      instantReference: instantReference,
      cibleT10: cible,
      evolue: evolue,
    );
    final String contenuJson = jsonEncode(contenu);

    // ── 10. Idempotence : une actualisation de MÊME instant de référence
    //     existe-t-elle déjà ? On la relit, on ne l'écrase pas.
    final List<Map<String, Object?>> existantes =
        await depot.requeteBruteParametree(
      'SELECT id, contenu FROM c56_actualisation '
      'WHERE id_pronostic_initial = ? AND instant_actualisation = ?',
      <Object?>[idPi, instantIso],
    );
    if (existantes.isNotEmpty) {
      final Object? contenuExistant = existantes.first['contenu'];
      final bool identique = contenuExistant == contenuJson;
      return ResultatActualisation(
        issue: identique
            ? IssueActualisation.dejaPresente
            : IssueActualisation.divergenceConservee,
        cleIdentite: cleIdentite,
        idActualisation: existantes.first['id'] as String?,
        idPronosticInitial: idPi,
        instantReference: instantReference,
        instantT0: a.instantT0,
        cibleT10: cible,
        controle: controle,
        contenuRelu: _decoder(contenuExistant),
        champEvolue: evolue,
        diagnostic: identique
            ? 'actualisation de même instant de référence DÉJÀ présente et '
                'identique : rien n\'a été réécrit.'
            : 'actualisation de même instant de référence DÉJÀ présente mais '
                'de contenu DIFFÉRENT : la première est CONSERVÉE, la seconde '
                'est refusée. Aucun écrasement.',
      );
    }

    // ── 11. ÉCRITURE. Un seul INSERT, aucune transaction multi-lignes : la
    //     ligne est autonome et sa clé étrangère garantit le rattachement.
    try {
      await depot.executerSqlParametre(
        'INSERT INTO c56_actualisation '
        '(id, id_pronostic_initial, instant_actualisation, '
        'nombre_partants_actualise, numeros_actualises, champ_evolue, '
        'contenu, version_contenu, cree_le) '
        'VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?)',
        <Object?>[
          idActualisation,
          idPi,
          instantIso,
          controle.nombrePartants,
          jsonEncode(_numerosTries(controle)),
          evolue ? 1 : 0,
          contenuJson,
          kVersionContenuActualisation,
          // ⚠️ ARB-52 : `cree_le` est l'instant RÉEL de persistance, jamais
          //    l'instant de référence. Confondre les deux effacerait la
          //    possibilité de mesurer un écart de décision.
          DateTime.now().toUtc().toIso8601String(),
        ],
      );
    } catch (e) {
      return ResultatActualisation(
        issue: IssueActualisation.echecEcriture,
        cleIdentite: cleIdentite,
        idPronosticInitial: idPi,
        instantReference: instantReference,
        instantT0: a.instantT0,
        cibleT10: cible,
        controle: controle,
        diagnostic: 'INSERT refusé ou interrompu : $e. Rien n\'est annoncé '
            'comme écrit.',
      );
    }

    // ── 12. RELECTURE ET CONFRONTATION. Sans elle, on ne saurait pas que la
    //     ligne existe : l'INSERT réussi n'est pas une preuve de persistance.
    final List<Map<String, Object?>> relues =
        await depot.requeteBruteParametree(
      'SELECT id, contenu, version_contenu, champ_evolue, '
      'nombre_partants_actualise, instant_actualisation, id_pronostic_initial '
      'FROM c56_actualisation WHERE id = ?',
      <Object?>[idActualisation],
    );
    if (relues.isEmpty) {
      return ResultatActualisation(
        issue: IssueActualisation.echecEcriture,
        cleIdentite: cleIdentite,
        idPronosticInitial: idPi,
        instantReference: instantReference,
        instantT0: a.instantT0,
        cibleT10: cible,
        controle: controle,
        diagnostic: 'écriture annoncée mais ligne INTROUVABLE à la relecture '
            'pour « $idActualisation ». La réussite n\'est pas corroborée par '
            'la base : on ne la présente pas comme acquise.',
      );
    }
    final Map<String, Object?> ligne = relues.first;
    if (ligne['contenu'] != contenuJson) {
      return ResultatActualisation(
        issue: IssueActualisation.divergenceConservee,
        cleIdentite: cleIdentite,
        idPronosticInitial: idPi,
        instantReference: instantReference,
        instantT0: a.instantT0,
        cibleT10: cible,
        controle: controle,
        contenuRelu: _decoder(ligne['contenu']),
        champEvolue: evolue,
        diagnostic: 'la ligne relue ne porte PAS le contenu produit : la base '
            'a conservé autre chose. L\'écriture de cet appel n\'est pas '
            'celle qui prévaut.',
      );
    }

    return ResultatActualisation(
      issue: IssueActualisation.ecrite,
      cleIdentite: cleIdentite,
      idActualisation: idActualisation,
      idPronosticInitial: idPi,
      instantReference: instantReference,
      instantT0: a.instantT0,
      cibleT10: cible,
      controle: controle,
      contenuRelu: _decoder(ligne['contenu']),
      champEvolue: evolue,
      diagnostic: 'état B écrit et RELU : ${controle.nombrePartants} partant(s), '
          'champ_evolue=${evolue ? 1 : 0}, '
          'classement=${_numerosTries(controle).join("-")}.',
    );
  }

  /// Relit la dernière actualisation enregistrée pour une course, sans rien
  /// calculer ni écrire. C'est la lecture d'APRÈS REDÉMARRAGE.
  Future<Map<String, Object?>?> relireDerniere(String cleIdentite) async {
    final String? idPi = await _lireIdPronosticInitial(cleIdentite);
    if (idPi == null) return null;
    final List<Map<String, Object?>> lignes =
        await depot.requeteBruteParametree(
      'SELECT id, instant_actualisation, nombre_partants_actualise, '
      'numeros_actualises, champ_evolue, contenu, version_contenu, cree_le '
      'FROM c56_actualisation WHERE id_pronostic_initial = ? '
      'ORDER BY instant_actualisation DESC LIMIT 1',
      <Object?>[idPi],
    );
    if (lignes.isEmpty) return null;
    final Map<String, Object?> l = lignes.first;
    // ⚠️ `contenu` est DECODÉ : rendre la chaîne brute ferait croire à un
    //    lecteur qu'il peut la traiter comme une map.
    return <String, Object?>{
      ...l,
      'contenu': _decoder(l['contenu']),
      'id_pronostic_initial': idPi,
    };
  }

  /// Nombre d'actualisations enregistrées pour une course (diagnostic).
  Future<int> compter(String cleIdentite) async {
    final String? idPi = await _lireIdPronosticInitial(cleIdentite);
    if (idPi == null) return 0;
    final List<Map<String, Object?>> l = await depot.requeteBruteParametree(
      'SELECT COUNT(*) AS n FROM c56_actualisation '
      'WHERE id_pronostic_initial = ?',
      <Object?>[idPi],
    );
    return (l.first['n'] as int?) ?? 0;
  }

  // ══════════════════════════════════════════════════════════════════════
  //  INTERNES
  // ══════════════════════════════════════════════════════════════════════

  Future<String?> _lireIdPronosticInitial(String cleIdentite) async {
    final List<Map<String, Object?>> lignes =
        await depot.requeteBruteParametree(
      'SELECT id FROM c56_pronostic_initial WHERE cle_identite = ?',
      <Object?>[cleIdentite],
    );
    if (lignes.isEmpty) return null;
    final Object? id = lignes.first['id'];
    return id is String && id.isNotEmpty ? id : null;
  }

  Future<bool> _verrouExiste(String idPi) async {
    final List<Map<String, Object?>> l = await depot.requeteBruteParametree(
      'SELECT id FROM c56_verrou WHERE id_pronostic_initial = ?',
      <Object?>[idPi],
    );
    return l.isNotEmpty;
  }

  /// L'état B diffère-t-il de A ?
  ///
  /// ★ CRITÈRE : le CLASSEMENT et les SCORES NORMALISÉS. C'est ce qui décide
  ///   de la lecture de l'utilisateur, et c'est ce que le verrou doit figer.
  ///   Une différence de score brut sans changement de rang n'est pas un
  ///   changement de pronostic : elle est conservée dans le contenu, mais ne
  ///   suffit pas à déclarer le champ « évolué ».
  static bool _champAEvolue(InstantaneT0 a, ResultatControleT0 b) {
    final Map<String, double> normA = <String, double>{
      for (final n in a.normalises) n.numero: n.scoreNormalise,
    };
    if (normA.length != b.scores.length) return true;
    for (final s in b.scores) {
      final double? nA = normA[s.numero];
      if (nA == null) return true;
      if ((nA - s.scoreNormalise).abs() > kToleranceRejeuT0) return true;
    }
    // Classement : la liste triée par rang, comparée terme à terme.
    final List<String> classA = (List<ScoreNormaliseT0>.from(a.normalises)
          ..sort((x, y) => x.rangInitial.compareTo(y.rangInitial)))
        .map((n) => n.numero)
        .toList(growable: false);
    final List<String> classB = b.classement;
    if (classA.length != classB.length) return true;
    for (int i = 0; i < classA.length; i++) {
      if (classA[i] != classB[i]) return true;
    }
    return false;
  }

  static List<String> _numerosTries(ResultatControleT0 c) =>
      c.classement;

  static Map<String, Object?> _construireContenu({
    required String cleIdentite,
    required String idPi,
    required InstantaneT0 a,
    required ResultatControleT0 controle,
    required DateTime instantReference,
    required DateTime cibleT10,
    required bool evolue,
  }) {
    final List<Map<String, Object?>> scores = <Map<String, Object?>>[
      for (final s in controle.scores)
        <String, Object?>{
          'numero': s.numero,
          'brut_t0': s.brutT0,
          'brut_t': s.brutT,
          'differentiel': s.differentiel,
          'terme_lambda': s.termeLambda,
          'score_s': s.scoreS,
          'score_normalise': s.scoreNormalise,
          'rang': s.rang,
        },
    ];
    final Map<String, Object?> admissibilite = <String, Object?>{
      for (final e in (controle.mouvCoteAdmissibilite ?? const {}).entries)
        e.key: <String, Object?>{
          'verdict': e.value.admissibilite.name,
          'score': e.value.score,
          'dernier_snap': e.value.dernierSnap?.toUtc().toIso8601String(),
          'variation_pct': e.value.variationPct,
          'motif': e.value.motif,
        },
    };
    return <String, Object?>{
      kCleVersionDansContenu: kVersionContenuActualisation,
      'cle_identite': cleIdentite,
      'id_pronostic_initial': idPi,
      'mode': ModeControleT0.actualisation.name,
      // ── PREUVES TEMPORELLES, TOUTES LES TROIS DISTINCTES (ARB-52)
      'instant_t0': a.instantT0.toUtc().toIso8601String(),
      'instant_reference': instantReference.toUtc().toIso8601String(),
      'cible_t10': cibleT10.toUtc().toIso8601String(),
      // ── PARAMÈTRES : ceux de A, à l'identique. Recopiés pour être
      //    VÉRIFIABLES sans jointure.
      'lambda': kLambdaT0,
      'calibration_figee': a.parametres.calibration,
      'normalisation_effectuee': a.parametres.normalisationEffectuee,
      'ratio_norme_initial': a.parametres.ratioNorme,
      'poids_effectifs': a.parametres.poidsEffectifs,
      // ── CONTENU ACTUALISÉ
      'nombre_partants': controle.nombrePartants,
      'champ_evolue': evolue,
      'classement': controle.classement,
      'scores': scores,
      'admissibilite_r': admissibilite,
      'confiance': controle.confiance,
      'libelle_rang1': controle.libelleRang1,
      'empreinte_a': a.empreinte,
    };
  }

  static Map<String, Object?>? _decoder(Object? brut) {
    if (brut is! String) return null;
    try {
      final Object? d = jsonDecode(brut);
      if (d is Map) return d.cast<String, Object?>();
      return null;
    } catch (_) {
      // Un contenu illisible n'est pas un contenu vide : on rend `null` et
      // l'appelant verra l'absence plutôt qu'une map fabriquée.
      return null;
    }
  }

  /// Identifiant déterministe de la ligne d'actualisation.
  ///
  /// ⚠️ Déterministe et non aléatoire : deux tentatives pour le MÊME couple
  ///    (pronostic, instant de référence) désignent la MÊME ligne. C'est ce
  ///    qui rend l'idempotence vérifiable.
  static String _idActualisation(String idPi, String instantIso) {
    final String h = sha256
        .convert(utf8.encode('$idPi|$instantIso'))
        .toString();
    return 'ac_${h.substring(0, 24)}';
  }

  /// Heure de départ UTILISABLE, ou `null`.
  ///
  /// MÊME règle que `ClotureTemporellePronostic` et `RaccordementT10` : la
  /// sentinelle `2000` de `ZtCourse.heureDateTime` n'est pas une heure.
  static DateTime? _departFiable(ZtCourse course) {
    final DateTime h = course.heureDateTime;
    if (h.year == kAnneeSentinelleDepart) return null;
    return h;
  }
}
