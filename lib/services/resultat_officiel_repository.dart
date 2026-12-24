// ═══════════════════════════════════════════════════════════════════════════
//  RESULTAT OFFICIEL REPOSITORY — persistance PARTAGÉE des résultats et
//  rapports officiels PMU, indexée par IDENTITÉ COMPLÈTE de course.
//
//  ★ CORRECTION BLOC 1 — périmètre financier (arbitrage utilisateur, point 3)
//
//  ───────────────────────────────────────────────────────────────────────────
//  POURQUOI CE FICHIER EXISTE — LA MESURE QUI L'IMPOSE
//  ───────────────────────────────────────────────────────────────────────────
//
//  Mesuré AVANT création (commandes rejouables) :
//
//    • `IaPronostic` ne porte AUCUN champ de rapport officiel : ses seuls
//      champs « financiers » sont `coteFavoriPmu` et `cotesPmuParNumero`
//      (`grep -n "coteFavoriPmu\|cotesPmuParNumero" ia_memory_models.dart`).
//    • `RapportPmu` n'avait AUCUN `toJson` (seulement un `fromJson` sans
//      appelant, et un `toString`). Un rapport reçu du PMU ne pouvait donc
//      pas être réécrit sur le stockage.
//    • La chaîne officielle existait entièrement en MÉMOIRE
//      (`PmuApiService.fetchRapportsDefinitifs` →
//      `ZoneTurfService.chargerResultatsCourseComplet` →
//      `chargerResultatOfficielCourse` → `resoudreGainTicketDepuisDonnees`)
//      mais n'était persistée NULLE PART : chaque outil de simulation devait
//      donc réinventer un calcul (cotes fixes 2.5 / 4.5, multiplicateurs
//      ×0.65 / ×0.7, `mise × (cote − 1)`).
//
//  Ce repository supprime la cause : les rapports officiels sont conservés
//  UNE fois, par course, et rejoués indéfiniment par la chaîne officielle.
//
//  ───────────────────────────────────────────────────────────────────────────
//  CE QUE CE FICHIER NE FAIT PAS — VOLONTAIREMENT
//  ───────────────────────────────────────────────────────────────────────────
//   • AUCUN calcul de gain. Il ne sait pas ce qu'est un ticket gagnant. Il
//     stocke et rend des RAPPORTS ; l'arbitrage appartient au moteur unique
//     (`moteur_gain_pmu.dart`, point 8 de l'arbitrage).
//   • AUCUN apprentissage. Il n'importe pas `ia_memory_service.dart` : il ne
//     peut donc ni appeler `enregistrerResultat`, ni toucher un seuil, ni
//     déclencher un gradient (point 9 de l'arbitrage).
//   • AUCUNE écriture dans les tickets réels (« Mes Paris »).
//   • AUCUNE requête réseau. La récupération est le rôle de
//     `chaine_financiere_officielle.dart` ; ce fichier ne connaît ni `http`
//     ni URL, et reste donc testable sans réseau.
//   • AUCUN écrasement d'un fait définitif par un autre. Voir
//     [ResultatEcritureResultat] : une divergence est SIGNALÉE, jamais
//     arbitrée en silence.
//
//  ───────────────────────────────────────────────────────────────────────────
//  MODÈLE DE STOCKAGE — copié sur `ArriveeOfficielleService`
//  ───────────────────────────────────────────────────────────────────────────
//
//  Shards MENSUELS, clé `resultat_officiel_pmu_v1_YYYY-MM`. Ce choix n'est pas
//  décoratif : il reproduit exactement le mécanisme déjà éprouvé des arrivées
//  (`arrivee_officielle_complete_v1_YYYY-MM`), ce qui apporte gratuitement :
//    • la découverte DYNAMIQUE des mois (`enumererClesSurStockage`) : un mois
//      ajouté par une version future reste lisible et sauvegardable ;
//    • la conservation SANS LIMITE de durée (aucun `removeWhere` par date) ;
//    • une file d'attente des écritures non confirmées qui survit au
//      redémarrage.
//
//  Aucune limite de rétention n'est appliquée ici, conformément au §11 du
//  mandat : « Tous les pronostics possédant un résultat officiel doivent être
//  conservés sans limite de durée. » Ce repository ne purge RIEN.
// ═══════════════════════════════════════════════════════════════════════════

import 'dart:convert';

import 'package:crypto/crypto.dart' show sha256;

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../utils/date_utils.dart' show dateDepuisCourseKey;
import '../utils/conservation_divergences.dart';
import '../utils/entier_identite.dart';
import '../utils/membres_json.dart';
import 'gain_calculator.dart' show RapportPmu;
import 'resultat_officiel_publie.dart' show publierResultatOfficielPersiste;
import '../services/prefs_coherence.dart';

// ═══════════════════════════════════════════════════════════════════════════
//  1. IDENTITÉ COMPLÈTE DE COURSE — date + réunion + course
// ═══════════════════════════════════════════════════════════════════════════

/// Identité COMPLÈTE et canonique d'une course PMU.
///
/// Le mandat exige une clé « date + réunion + course ». Cette classe la rend
/// explicite plutôt que de la laisser implicite dans une chaîne :
///
///   • [numReunion] et [numCourse] sont des entiers, donc `R1` et `R01` sont
///     la MÊME course (ce qu'une comparaison de chaînes ne garantit pas) ;
///   • [date] est un [DateTime] normalisé au jour, donc une heure parasite ne
///     peut pas créer une seconde identité pour la même course.
///
/// [versCourseKey] rend la forme `R{numR}C{numC}_{ddmmyyyy}` — exactement le
/// format de `buildCourseKey()` (`arrivee_reelle_widget.dart:26`) et de
/// `TrackedCourse.key`. C'est ce qui permet de raccorder ce repository aux
/// pronostics existants SANS modifier ni leur clé, ni leur contenu.
class IdentiteCoursePmu {
  /// Numéro de réunion (1, 2, …). Strictement positif.
  final int numReunion;

  /// Numéro de course dans la réunion (1, 2, …). Strictement positif.
  final int numCourse;

  /// Date de la course, normalisée au jour.
  final DateTime date;

  const IdentiteCoursePmu({
    required this.numReunion,
    required this.numCourse,
    required this.date,
  });

  /// `true` si les trois composantes sont exploitables.
  bool get estValide =>
      numReunion > 0 &&
      numCourse > 0 &&
      date.year >= 1900 &&
      date.year <= 2200;

  /// Forme `R{numR}C{numC}_{ddmmyyyy}` — identique à `buildCourseKey()`.
  String get courseKey {
    final d = date.day.toString().padLeft(2, '0');
    final m = date.month.toString().padLeft(2, '0');
    return 'R${numReunion}C${numCourse}_$d$m${date.year}';
  }

  /// Mois `YYYY-MM`, pour le shard mensuel. `null` si l'identité est invalide.
  String? get mois {
    if (!estValide) return null;
    final m = date.month.toString().padLeft(2, '0');
    return '${date.year}-$m';
  }

  /// Forme `ddmmyyyy` exigée par `PmuApiService` et `ZoneTurfService`.
  String get dateApi {
    final d = date.day.toString().padLeft(2, '0');
    final m = date.month.toString().padLeft(2, '0');
    return '$d$m${date.year}';
  }

  /// Lit une identité depuis une `courseKey` existante.
  ///
  /// Délègue ENTIÈREMENT à `dateDepuisCourseKey` (`utils/date_utils.dart`), qui
  /// refuse toute date calendaire invalide (31/02, 29/02 non bissextile…) et
  /// tolère les suffixes `_ia`, `_<millisecondes>`. Aucune date de
  /// remplacement n'est jamais fabriquée : une clé douteuse rend `null`.
  static IdentiteCoursePmu? depuisCourseKey(String courseKey) {
    final cle = courseKey.trim();
    if (cle.isEmpty) return null;

    final m = RegExp(r'^R(\d+)C(\d+)_').firstMatch(cle);
    if (m == null) return null;
    final numR = int.tryParse(m.group(1)!);
    final numC = int.tryParse(m.group(2)!);
    if (numR == null || numC == null) return null;

    final iso = dateDepuisCourseKey(cle);
    if (iso == null) return null;
    final parts = iso.split('-');
    if (parts.length != 3) return null;
    final annee = int.tryParse(parts[0]);
    final mois = int.tryParse(parts[1]);
    final jour = int.tryParse(parts[2]);
    if (annee == null || mois == null || jour == null) return null;

    final identite = IdentiteCoursePmu(
      numReunion: numR,
      numCourse: numC,
      date: DateTime(annee, mois, jour),
    );
    return identite.estValide ? identite : null;
  }

  /// Construit une identité depuis une [DateTime] et les deux numéros.
  /// Rend `null` si la date n'est pas un jour réel — aucune normalisation
  /// silencieuse n'est acceptée (contrôle par aller-retour).
  static IdentiteCoursePmu? construire({
    required DateTime? date,
    required int? numReunion,
    required int? numCourse,
  }) {
    if (date == null || numReunion == null || numCourse == null) return null;
    final jour = DateTime(date.year, date.month, date.day);
    if (jour.year != date.year ||
        jour.month != date.month ||
        jour.day != date.day) {
      return null;
    }
    final id = IdentiteCoursePmu(
      numReunion: numReunion,
      numCourse: numCourse,
      date: jour,
    );
    return id.estValide ? id : null;
  }

  @override
  bool operator ==(Object other) =>
      other is IdentiteCoursePmu &&
      other.numReunion == numReunion &&
      other.numCourse == numCourse &&
      other.date.year == date.year &&
      other.date.month == date.month &&
      other.date.day == date.day;

  @override
  int get hashCode =>
      Object.hash(numReunion, numCourse, date.year, date.month, date.day);

  @override
  String toString() => 'IdentiteCoursePmu($courseKey)';
}

// ═══════════════════════════════════════════════════════════════════════════
//  2. L'ENTRÉE PERSISTÉE
// ═══════════════════════════════════════════════════════════════════════════

/// Ce qui est conservé pour UNE course : l'arrivée officielle, les rapports
/// publiés, les statuts des partants, et l'état du drapeau « définitif ».
///
/// ⚠️ Cette entrée n'est PAS un verdict. Elle ne dit pas si un pari est
///    gagnant : elle dit ce que le PMU a PUBLIÉ. La différence est ce qui
///    permet de rejouer n'importe quel ticket, passé ou simulé, sans jamais
///    figer un résultat.
class EntreeResultatOfficiel {
  /// Identité de la course (porte `courseKey` par [IdentiteCoursePmu]).
  final IdentiteCoursePmu identite;

  /// Groupes d'arrivée officiels, ex æquo préservés. `null` = inconnus.
  final List<List<int>>? arriveeGroupes;

  /// `true` = définitif, `false` = provisoire, `null` = l'API est muette.
  final bool? arriveeDefinitive;

  /// Rapports officiels publiés, TELLS QUELS.
  final List<RapportPmu> rapports;

  /// Statuts bruts des partants (`numéro → statut PMU`), tels que la source
  /// les a donnés. `null` = information indisponible.
  final Map<int, String>? statutsPartants;

  /// Instant de la dernière écriture de cette entrée.
  final DateTime? dateRecuperation;

  const EntreeResultatOfficiel({
    required this.identite,
    required this.arriveeGroupes,
    required this.arriveeDefinitive,
    required this.rapports,
    this.statutsPartants,
    this.dateRecuperation,
  });

  /// `true` si l'entrée porte au moins un rapport officiel exploitable.
  bool get porteDesRapports => rapports.isNotEmpty;

  /// `true` si l'entrée porte une arrivée exploitable.
  bool get porteUneArrivee =>
      arriveeGroupes != null &&
      arriveeGroupes!.isNotEmpty &&
      arriveeGroupes!.every((g) => g.isNotEmpty);

  /// `true` si l'arrivée est explicitement provisoire.
  bool get estProvisoire => arriveeDefinitive == false;

  /// ★ CORRECTION BLOC 1 (validation financière) — `true` si le caractère
  /// définitif de l'arrivée est INCONNU, c'est-à-dire si le drapeau
  /// `arriveeDefinitive` n'a jamais pu être lu (`null`).
  ///
  /// DÉFAUT MESURÉ (test `8.2`, ROUGE, trace `PMU drapeau définitif: HTTP 503
  /// → source indisponible, valeur non inventée` puis AUCUNE requête réseau au
  /// second appel) : `estProvisoire` vaut `arriveeDefinitive == false`, donc
  /// une entrée à drapeau `null` renvoie **`false`**. Elle était par
  /// conséquent jugée « non provisoire », servie depuis le stockage à l'étape
  /// ① de `obtenirResultatOfficiel` — et le drapeau n'était PLUS JAMAIS
  /// redemandé. Une panne momentanée de l'endpoint par course figeait donc la
  /// course dans un état définitif par défaut, ce que rien ne démontre.
  ///
  /// « Inconnu » n'est ni « définitif » ni « provisoire » : c'est une ABSENCE
  /// D'INFORMATION, et elle ne doit pas être confondue avec un fait établi.
  bool get estDefinitiveInconnue => arriveeDefinitive == null;

  /// `true` si l'entrée peut fonder un calcul : arrivée + au moins un rapport.
  bool get estExploitable => porteUneArrivee && porteDesRapports;

  /// Empreinte de déduplication d'un rapport : deux rapports sont le MÊME
  /// rapport publié si et seulement si code, libellé, combinaison, rang et
  /// mise de base coïncident. Le montant est VOLONTAIREMENT exclu : un
  /// dividende corrigé par l'opérateur doit pouvoir remplacer l'ancien.
  static String empreinteRapport(RapportPmu r) =>
      '${r.codePariOfficiel}\u0001${r.libelleOfficiel}\u0001'
      '${r.combinaison}\u0001${r.rangCombinaisonPayable}\u0001'
      '${r.miseBaseCentimes}';

  Map<String, dynamic> toJson() => <String, dynamic>{
        'numReunion': identite.numReunion,
        'numCourse': identite.numCourse,
        'date': identite.courseKey.substring(
            identite.courseKey.lastIndexOf('_') + 1),
        'arriveeGroupes': arriveeGroupes,
        'arriveeDefinitive': arriveeDefinitive,
        'rapports': rapports.map((r) => r.toJson()).toList(),
        // Clés JSON obligatoirement des chaînes : la conversion est faite ici
        // et défaite à la lecture. Aucune valeur n'est transformée.
        'statutsPartants': statutsPartants?.map((k, v) => MapEntry('$k', v)),
        'dateRecuperation': dateRecuperation?.toIso8601String(),
      };

  /// Lecture TOLÉRANTE : une entrée illisible rend `null` plutôt que d'être
  /// reconstruite par approximation. Une entrée partiellement lisible est
  /// acceptée avec ses seuls champs valides — jamais complétée.
  static EntreeResultatOfficiel? fromJson(
    Map<String, dynamic> j, {
    required String courseKeyFallback,
  }) {
    // Identité : reconstruite depuis les champs, à défaut depuis la clé.
    // ★ É10 renforcée / PC-01 (E10-08, E10-09) — IDENTITÉ STRICTE.
    //
    //   Avant : `(x as num?)?.toInt()` tronquait 7.5 en 7 et saturait 1e20 ;
    //   une identité invalide était REMPLACÉE par celle de la clé de
    //   rangement, ce qui servait le contenu d'une course sous l'identité
    //   d'une autre.
    //
    //   Désormais : si le contenu porte une identité, elle doit être
    //   strictement valide, sinon l'entrée n'est pas lue. La clé ne sert de
    //   repli que pour une entrée qui ne porte AUCUN champ d'identité.
    IdentiteCoursePmu? identite;
    final d = j['date'];
    final bool porteUneIdentite = j.containsKey('numReunion') ||
        j.containsKey('numCourse') ||
        j.containsKey('date');
    if (porteUneIdentite) {
      if (d is String && d.length == 8) {
        identite = IdentiteCoursePmu.construire(
          date: IdentiteCoursePmu.depuisCourseKey('R1C1_$d')?.date,
          numReunion: entierIdentiteStrict(j['numReunion']),
          numCourse: entierIdentiteStrict(j['numCourse']),
        );
      }
    } else {
      identite = IdentiteCoursePmu.depuisCourseKey(courseKeyFallback);
    }
    if (identite == null) return null;

    List<List<int>>? groupes;
    final g = j['arriveeGroupes'];
    if (g is List) {
      final out = <List<int>>[];
      var ok = true;
      for (final groupe in g) {
        if (groupe is! List) {
          ok = false;
          break;
        }
        final nums = <int>[];
        for (final n in groupe) {
          final v = n is num ? entierIdentiteStrict(n) : int.tryParse('$n');
          if (v == null) {
            ok = false;
            break;
          }
          nums.add(v);
        }
        if (!ok) break;
        out.add(nums);
      }
      if (ok) groupes = out;
    }

    final rapports = <RapportPmu>[];
    final rj = j['rapports'];
    if (rj is List) {
      for (final item in rj) {
        if (item is! Map) continue;
        try {
          rapports.add(RapportPmu.fromJson(Map<String, dynamic>.from(item)));
        } catch (e) {
          if (kDebugMode) {
            debugPrint('[ResultatOfficielRepo] rapport illisible ignoré: $e');
          }
        }
      }
    }

    Map<int, String>? statuts;
    final sp = j['statutsPartants'];
    if (sp is Map) {
      final out = <int, String>{};
      sp.forEach((k, v) {
        final num = int.tryParse('$k');
        if (num != null && v is String) out[num] = v;
      });
      statuts = out;
    }

    final dr = j['dateRecuperation'];

    return EntreeResultatOfficiel(
      identite: identite,
      arriveeGroupes: groupes,
      arriveeDefinitive: j['arriveeDefinitive'] is bool
          ? j['arriveeDefinitive'] as bool
          : null,
      rapports: List<RapportPmu>.unmodifiable(rapports),
      statutsPartants: statuts,
      dateRecuperation: dr is String ? DateTime.tryParse(dr) : null,
    );
  }

  @override
  String toString() => 'EntreeResultatOfficiel(${identite.courseKey} | '
      '${arriveeGroupes?.length ?? 0} groupe(s) | '
      '${rapports.length} rapport(s) | '
      'definitif=${arriveeDefinitive ?? "?"})';
}

// ═══════════════════════════════════════════════════════════════════════════
//  3. STATUT D'UNE ÉCRITURE — jamais d'écrasement silencieux
// ═══════════════════════════════════════════════════════════════════════════

/// Ce qui est arrivé à une écriture. Aucune de ces valeurs ne perd de donnée
/// en silence : chacune nomme précisément l'effet produit.
enum StatutEcritureResultat {
  /// Aucune entrée n'existait : elle a été créée.
  creee,

  /// Entrée existante enrichie (rapports ajoutés) sans rien perdre.
  enrichie,

  /// Entrée strictement identique : rien n'a été réécrit (déduplication).
  identique,

  /// Entrée provisoire remplacée par une entrée définitive. Mise à jour
  /// AUTORISÉE par le mandat (« mise à jour des résultats incomplets ou
  /// provisoires »).
  provisoireDevenueDefinitive,

  /// Deux entrées DÉFINITIVES divergent. L'entrée locale est CONSERVÉE, la
  /// nouvelle n'est pas écrite : on ne réécrit pas un fait officiel déjà
  /// établi. Le `courseKey` est signalé à l'appelant pour audit.
  conflitDefinitif,

  /// Écriture refusée : identité invalide, ou entrée sans rien d'exploitable.
  refusee,

  /// Échec technique d'écriture (stockage). La donnée reste en file d'attente.
  echecEcriture,
}

/// Résultat d'une écriture, avec le détail nécessaire à l'audit.
class ResultatEcritureResultat {
  final StatutEcritureResultat statut;
  final String? courseKey;
  final String? motif;

  const ResultatEcritureResultat(this.statut, {this.courseKey, this.motif});

  bool get estEcrit =>
      statut == StatutEcritureResultat.creee ||
      statut == StatutEcritureResultat.enrichie ||
      statut == StatutEcritureResultat.provisoireDevenueDefinitive;

  bool get estConflit => statut == StatutEcritureResultat.conflitDefinitif;

  @override
  String toString() => 'ResultatEcritureResultat(${statut.name}'
      '${courseKey == null ? '' : ' $courseKey'}'
      '${motif == null ? '' : ' — $motif'})';
}

// ═══════════════════════════════════════════════════════════════════════════
//  4. LE REPOSITORY
// ═══════════════════════════════════════════════════════════════════════════

/// Préfixe des clés de shard mensuel.
const String kResultatOfficielStoragePrefix = 'resultat_officiel_pmu_v1_';

/// Clé de la file d'attente des écritures non confirmées.
///
/// ★ É10 renforcée / PC-01 (contrôle résiduel LR-07, LR-08, LR-15). Jusqu'à
///   R21 cette clé était lue, exportée et exemptée du reset sans jamais être
///   écrite : une entrée dont l'écriture de mois échouait n'était conservée
///   qu'en mémoire (mesuré, `journaux/CORR_PC01b_AVANT.log`). Elle est
///   désormais écrite à chaque échec, relue au chargement et rejouée une fois
///   par processus ; elle est retirée dès que la file est vide.
///
///   Forme : objet `clé de course → entrée`. Un membre non compris est
///   recopié tel quel ; une file entièrement illisible n'est jamais écrasée.
const String kResultatOfficielPendingKey = 'resultat_officiel_pending_v1';

/// Conservation SÉPARÉE des résultats divergents (arbitrage du 12/12/2026).
///
/// Cette clé ne commence pas par [kResultatOfficielStoragePrefix] : ce n'est
/// pas un mois de résultats, elle n'est lue par aucun calcul, jamais servie.
const String kResultatOfficielDivergencesKey =
    'resultat_officiel_divergences_v1';

/// Version du format sérialisé.
const int kResultatOfficielFormatVersion = 1;

/// Repository PARTAGÉ des résultats et rapports officiels.
///
/// Un seul exemplaire dans toute l'application : les outils de simulation
/// (backtesting, Martingale) et les écrans lisent donc la MÊME donnée
/// officielle, et une seule récupération réseau sert à tous. C'est la
/// condition d'unicité du moteur financier (point 8 de l'arbitrage).
/// Une entrée conservée sur le stockage mais jamais servie (PC-01).
class EntreeIsoleeResultat {
  final String mois;

  /// Clé de rangement actuelle sur le stockage.
  final String cle;

  /// Clé sous laquelle l'entrée était rangée à l'origine.
  final String cleOrigine;

  /// D'où vient l'entrée (stockage local, sauvegarde, récupération).
  final String provenance;
  final String motif;

  /// Valeur d'origine, inchangée.
  final String texteBrut;

  /// `true` si l'entrée a dû quitter sa clé d'origine : elle est alors rangée
  /// dans une enveloppe qui garde cette clé et la provenance.
  final bool enveloppee;

  const EntreeIsoleeResultat({
    required this.mois,
    required this.cle,
    required this.motif,
    required this.texteBrut,
    String? cleOrigine,
    this.provenance = kProvenanceStockageLocal,
    this.enveloppee = false,
  }) : cleOrigine = cleOrigine ?? cle;

  /// Texte écrit sur le stockage sous [cle].
  String get texteStocke => enveloppee
      ? enveloppeIsolee(
          cleOrigine: cleOrigine,
          provenance: provenance,
          motif: motif,
          texteBrut: texteBrut)
      : texteBrut;

  String get empreinte => sha256.convert(utf8.encode(texteBrut)).toString();
}

String _cleIsoleeLibre(String cleOrigine, bool Function(String) prise) {
  var libre = '#isolee:$cleOrigine';
  var n = 1;
  while (prise(libre)) {
    libre = '#isolee${++n}:$cleOrigine';
  }
  return libre;
}

class _LectureShard {
  final Map<String, EntreeResultatOfficiel> valides = {};
  final Map<String, ({EntreeResultatOfficiel entree, String texte})> origine =
      {};
  final Map<String, EntreeIsoleeResultat> isolees = {};
  final Set<String> avecPerte = {};

  /// Isole une entrée. Elle garde sa clé d'origine tant que celle-ci est
  /// libre ; sinon ([deplacer]) elle est rangée sous une clé dérivée, dans une
  /// enveloppe qui conserve sa clé d'origine.
  void isoler(String mois, String cleOrigine, String texte, String motif,
      {bool deplacer = false}) {
    final bool env = deplacer ||
        isolees.containsKey(cleOrigine) ||
        valides.containsKey(cleOrigine);
    final String cle = env
        ? _cleIsoleeLibre(cleOrigine,
            (k) => isolees.containsKey(k) || valides.containsKey(k))
        : cleOrigine;
    isolees[cle] = EntreeIsoleeResultat(
        mois: mois,
        cle: cle,
        cleOrigine: cleOrigine,
        motif: motif,
        texteBrut: texte,
        enveloppee: env);
  }
}

class ResultatOfficielRepository {
  ResultatOfficielRepository._();
  static final ResultatOfficielRepository instance =
      ResultatOfficielRepository._();

  /// Shards décodés : mois (`YYYY-MM`) → (courseKey → entrée).
  final Map<String, Map<String, EntreeResultatOfficiel>> _shards = {};

  /// Entrées dont l'écriture n'a pas été confirmée. Jamais abandonnées.
  final Map<String, EntreeResultatOfficiel> _enAttente = {};

  // ★ É10 renforcée / PC-01 — préservation des données d'origine.
  //
  //   `_origine`  : texte d'origine de chaque entrée servie, pour la réécrire
  //                 à l'identique tant qu'elle n'a pas changé.
  //   `_isolees`  : entrées présentes sur le stockage mais NON servies (clé,
  //                 identité ou mois contradictoires, contenu illisible). Leur
  //                 texte est conservé et réécrit tel quel.
  //   `_avecPerte`: entrées servies dont une partie n'a pas été comprise ;
  //                 elles ne sont jamais réécrites sous une forme appauvrie.
  //   `_moisProteges` : mois dont le contenu entier est illisible ; aucune
  //                 écriture ne les remplace.
  final Map<String, Map<String, ({EntreeResultatOfficiel entree, String texte})>>
      _origine = {};
  final Map<String, Map<String, EntreeIsoleeResultat>> _isolees = {};
  final Map<String, Set<String>> _avecPerte = {};
  final Map<String, String> _moisProteges = {};

  // ★ PC-01 (contrôle résiduel) — file d'attente durable.
  //   `_fileOrigine`    : texte d'origine des entrées relues de la file.
  //   `_fileIncomprise` : membres de la file non compris, recopiés tels quels.
  //   `_fileIllisible`  : la file entière est illisible ; elle n'est jamais
  //                       écrasée, et rien n'y est donc ajouté.
  final Map<String, ({EntreeResultatOfficiel entree, String texte})>
      _fileOrigine = {};
  final List<MembreJson> _fileIncomprise = [];
  bool _fileIllisible = false;
  bool _rejeuFileEffectue = false;

  /// Entrées de la file dont l'arrivée contredit celle du mois. Elles restent
  /// en file, non servies : aucun arbitrage n'est fait à leur place.
  final Set<String> _fileEnConflit = <String>{};

  /// Clés des entrées de file en conflit avec le mois, triées.
  List<String> get clesFileEnConflit => _fileEnConflit.toList()..sort();

  // ★ PC-01, arbitrage du 12/12/2026 — versions divergentes.
  //   Une arrivée officielle différente de celle déjà conservée (restauration
  //   ou nouvelle récupération) n'est ni servie ni perdue : elle est gardée
  //   ici, à part. `entreePourIdentite`, `toutesLesEntrees` et les lecteurs
  //   de mois ne consultent jamais ce conteneur.
  final ConservationDivergences _divergences =
      ConservationDivergences(kResultatOfficielDivergencesKey);

  /// Versions divergentes conservées. Diagnostic uniquement.
  List<VersionDivergente> get versionsDivergentes => _divergences.versions;
  int get nbVersionsDivergentes => _divergences.nb;

  Future<IssueConservation> _conserverDivergence(
    EntreeResultatOfficiel e, {
    required String provenance,
    required String motif,
    String? texteBrut,
  }) =>
      _divergences.conserver(
        cleOrigine: e.identite.courseKey,
        provenance: provenance,
        motif: motif,
        texteBrut: texteBrut ?? jsonEncode(e.toJson()),
        // Même arrivée et même caractère définitif = même version, quelle
        // que soit l'heure de récupération.
        signature: 'arrivee:${jsonEncode(e.arriveeGroupes)}'
            '|definitive:${e.arriveeDefinitive}',
      );

  /// Entrées dont l'écriture n'est pas confirmée, encore servies.
  int get nbEnAttente => _enAttente.length;

  /// `true` si la file présente sur le stockage n'a pas pu être lue.
  bool get fileAttenteIllisible => _fileIllisible;

  /// Entrées présentes sur le stockage et non servies, avec leur motif.
  List<EntreeIsoleeResultat> get entreesIsolees =>
      List<EntreeIsoleeResultat>.unmodifiable(
          _isolees.values.expand((m) => m.values));

  int get nbEntreesIsolees =>
      _isolees.values.fold(0, (s, m) => s + m.length);

  /// Mois dont le contenu est illisible et que rien ne remplacera.
  Map<String, String> get moisProteges =>
      Map<String, String>.unmodifiable(_moisProteges);

  bool _charge = false;
  Future<void>? _chargementEnCours;

  /// État public, en lecture seule, pour l'audit.
  String? derniereErreur;
  bool dernierEcritureConfirmee = true;

  /// Sérialise les écritures : deux écritures ne peuvent pas s'entrelacer.
  Future<void> _chaineEcriture = Future<void>.value();

  // ── Lecture d'état ──────────────────────────────────────────────────────

  bool get estCharge => _charge;

  /// Nombre total d'entrées conservées, tous mois confondus.
  int get nbEntrees => _shards.values.fold(0, (s, m) => s + m.length);

  /// Mois connus, triés.
  List<String> get moisConnus => _shards.keys.toList()..sort();

  /// Toutes les entrées conservées. COPIE : l'appelant ne peut pas muter l'état.
  List<EntreeResultatOfficiel> get toutesLesEntrees =>
      List<EntreeResultatOfficiel>.unmodifiable(
        _shards.values.expand((m) => m.values),
      );

  /// Toutes les entrées EXPLOITABLES (arrivée + au moins un rapport).
  List<EntreeResultatOfficiel> get entreesExploitables =>
      List<EntreeResultatOfficiel>.unmodifiable(
        toutesLesEntrees.where((e) => e.estExploitable),
      );

  // ── Helpers de clé ──────────────────────────────────────────────────────

  static String cleStockageMois(String mois) =>
      '$kResultatOfficielStoragePrefix$mois';

  /// Mois d'une clé de stockage, ou `null` si la forme n'est pas stricte.
  static String? moisDepuisCleStockage(String cle) {
    if (!cle.startsWith(kResultatOfficielStoragePrefix)) return null;
    final mois = cle.substring(kResultatOfficielStoragePrefix.length);
    if (mois.length != 7 || mois[4] != '-') return null;
    final annee = mois.substring(0, 4);
    final m = mois.substring(5, 7);
    if (int.tryParse(annee) == null) return null;
    final mi = int.tryParse(m);
    if (mi == null || mi < 1 || mi > 12) return null;
    return mois;
  }

  /// Découverte DYNAMIQUE des clés de shard présentes sur le stockage.
  Future<List<String>> enumererClesSurStockage() async {
    // ★ COHÉRENCE PREFS : énumération ATOMIQUE du STOCKAGE (reload + getKeys
    //   dans la même section) — un cache amputé par un `reload()` concurrent
    //   masquait des shards présents sur le disque (défaut mesuré R01c-B).
    return PrefsCoherence.instance
        .clesAvecPrefixe(kResultatOfficielStoragePrefix);
  }

  // ── Chargement ──────────────────────────────────────────────────────────

  /// Charge tous les shards mensuels. Idempotent, n'échoue jamais bruyamment :
  /// une panne de stockage ne doit pas bloquer l'application.
  Future<void> charger() {
    if (_charge) return Future<void>.value();
    final enCours = _chargementEnCours;
    if (enCours != null) return enCours;
    final future = _chargerInterne();
    _chargementEnCours = future;
    return future;
  }

  Future<void> _chargerInterne() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await _divergences.charger();
      final cles = await enumererClesSurStockage();
      for (final cle in cles) {
        final mois = moisDepuisCleStockage(cle);
        if (mois == null) continue;
        final brut = prefs.getString(cle);
        if (brut == null || brut.isEmpty) continue;
        final lecture = _lireShard(brut, mois);
        if (lecture == null) {
          // ★ PC-01 (E10-13) : un mois illisible n'est PAS un mois vide. Il
          //   est protégé : aucune écriture ne le remplacera.
          _moisProteges[mois] = 'contenu indécodable ou de format plus récent';
          continue;
        }
        _adopter(mois, lecture);
      }
      final fileBrute = prefs.getString(kResultatOfficielPendingKey);
      if (fileBrute != null && fileBrute.isNotEmpty) _lireFile(fileBrute);
      _signalerIntegrite();
      _charge = true;
    } catch (e) {
      derniereErreur = '$e';
      _charge = true; // ne jamais bloquer
    } finally {
      _chargementEnCours = null;
    }
    await _rejouerFile();
  }

  void _adopter(String mois, _LectureShard lecture) {
    _shards[mois] = lecture.valides;
    _origine[mois] = lecture.origine;
    _avecPerte[mois] = lecture.avecPerte;
    if (lecture.isolees.isNotEmpty) _isolees[mois] = lecture.isolees;
  }

  /// Renseigne [derniereErreur] quand le stockage contient des entrées
  /// isolées ou des mois protégés. La purge s'en sert pour rester prudente.
  void _signalerIntegrite() {
    final int n = nbEntreesIsolees;
    // ★ PC-01 (contrôle résiduel) : la file d'attente est désormais écrite.
    //   Une file illisible ou partiellement comprise peut donc cacher un
    //   résultat officiel : elle est signalée, plus avalée en silence (R-2).
    final bool fileDouteuse = _fileIllisible ||
        _fileIncomprise.isNotEmpty ||
        _fileEnConflit.isNotEmpty;
    // Les versions divergentes conservées à part ne rendent pas la source
    // douteuse : la donnée servie est intacte. Elles sont seulement comptées.
    if (n == 0 && _moisProteges.isEmpty && !fileDouteuse) return;
    derniereErreur = 'intégrité L1 : $n entrée(s) isolée(s), '
        '${_moisProteges.length} mois protégé(s)'
        '${_fileIllisible ? ', file d\'attente illisible (conservée intacte)' : ''}'
        '${_fileIncomprise.isEmpty ? '' : ', ${_fileIncomprise.length} élément(s) de file non compris (conservés)'}'
        '${_fileEnConflit.isEmpty ? '' : ', ${_fileEnConflit.length} entrée(s) de file en conflit avec le mois (conservées, non arbitrées)'}';
    if (kDebugMode) {
      debugPrint('[ResultatOfficielRepo] $derniereErreur');
      for (final e in entreesIsolees) {
        debugPrint('[ResultatOfficielRepo]   isolée ${e.mois}/${e.cle} : ${e.motif}');
      }
    }
  }

  /// Lit le texte d'un mois. Rend `null` si le mois entier est illisible.
  ///
  /// ★ PC-01 — trois règles :
  ///   • une entrée n'est SERVIE que si sa clé de rangement, l'identité
  ///     qu'elle porte et le mois de stockage concordent (E10-08, E10-10) ;
  ///   • une entrée non servie est ISOLÉE : son texte d'origine est conservé
  ///     tel quel et réécrit tel quel (E10-13) ;
  ///   • le contrôle de précision s'exerce sur le texte, avant décodage
  ///     (E10-R1).
  _LectureShard? _lireShard(String brut, String mois) {
    try {
      final decode = jsonDecode(brut);
      if (decode is! Map) return null;
      final version = decode['version'];
      if (version is num && version > kResultatOfficielFormatVersion) {
        return null;
      }
      // Une racine qui porte autre chose que `version` et `entrees`, ou
      // `entrees` deux fois, n'est pas comprise en entier : le mois est
      // protégé, rien n'y est réécrit.
      final bool enveloppe = decode['entrees'] is Map;
      if (enveloppe &&
          !racineJsonConforme(brut,
              attendues: const <String>{'version', 'entrees'},
              obligatoires: const <String>{'entrees'})) {
        return null;
      }
      final membres = membresObjetJson(brut,
          sousCle: enveloppe ? 'entrees' : null,
          ignorer: const <String>{'version'});
      if (membres == null) return null;

      final out = _LectureShard();
      final parCle = <String, List<MembreJson>>{};
      for (final m in membres) {
        parCle.putIfAbsent(m.cle, () => <MembreJson>[]).add(m);
      }
      // 1. Entrées déjà isolées sous une clé dérivée : relues telles quelles.
      for (final e in parCle.entries) {
        if (e.value.length != 1 || !e.key.startsWith('#')) continue;
        final m = e.value.single;
        final env = lireEnveloppeIsolee(m.texte);
        out.isolees[m.cle] = env == null
            ? EntreeIsoleeResultat(
                mois: mois,
                cle: m.cle,
                motif: 'entrée isolée, forme antérieure',
                texteBrut: m.texte)
            : EntreeIsoleeResultat(
                mois: mois,
                cle: m.cle,
                cleOrigine: env.cleOrigine,
                provenance: env.provenance,
                motif: env.motif,
                texteBrut: env.texteBrut,
                enveloppee: true);
      }
      // 2. Les autres.
      for (final e in parCle.entries) {
        final occ = e.value;
        if (occ.length == 1) {
          if (e.key.startsWith('#')) continue;
          final String? motif = _motifIsolement(occ.single, mois, out);
          if (motif != null) out.isoler(mois, e.key, occ.single.texte, motif);
          continue;
        }
        // Clé répétée. Le décodeur standard ne garderait que la dernière
        // occurrence : ce serait choisir à la place de la donnée.
        final bool identiques = !e.key.startsWith('#') &&
            occ.every((m) => m.texte == occ.first.texte);
        if (identiques) {
          final String? motif = _motifIsolement(occ.last, mois, out);
          if (motif != null) out.isoler(mois, e.key, occ.last.texte, motif);
          for (var i = 0; i < occ.length - 1; i++) {
            out.isoler(mois, e.key, occ[i].texte,
                'clé répétée, contenu identique',
                deplacer: true);
          }
        } else {
          for (final m in occ) {
            out.isoler(mois, e.key, m.texte,
                'clé répétée, contenus différents : aucune occurrence '
                'n\'est choisie',
                deplacer: true);
          }
        }
      }
      return out;
    } catch (e) {
      if (kDebugMode) {
        debugPrint('[ResultatOfficielRepo] shard $mois illisible: $e');
      }
      return null;
    }
  }

  /// Range l'entrée parmi les valides et rend `null`, ou rend le motif de
  /// son isolement.
  String? _motifIsolement(MembreJson m, String mois, _LectureShard out) {
    // Contrôles sur le TEXTE, avant décodage : le décodeur arrondit un
    // littéral trop précis et ne garde que la dernière occurrence d'un champ
    // répété. Les clés sont comparées une fois décodées.
    final String? defaut = defautIdentiteTexte(m.texte,
        champsEntiers: const <String>{'numReunion', 'numCourse'},
        champsUniques: const <String>{'date'});
    if (defaut != null) return defaut;
    final champs = membresObjetJson(m.texte);
    if (champs != null) {
      final vus = <String>{};
      for (final c in champs) {
        if (!vus.add(c.cle)) {
          return 'champ « ${c.cle} » porté plusieurs fois : aucune '
              'occurrence n\'est choisie';
        }
        if (c.cle == 'arriveeGroupes' && nombreAltereDansTexte(c.texte)) {
          return 'arrivée : numéro altéré avant décodage (E10-R1)';
        }
      }
    }
    Object? v;
    try {
      v = jsonDecode(m.texte);
    } catch (_) {
      return 'valeur indécodable';
    }
    if (v is! Map) return 'valeur non objet';
    EntreeResultatOfficiel? e;
    try {
      e = EntreeResultatOfficiel.fromJson(Map<String, dynamic>.from(v),
          courseKeyFallback: m.cle);
    } catch (_) {
      e = null;
    }
    if (e == null) return 'identité absente, invalide ou illisible (E10-09)';
    if (e.identite.courseKey != m.cle) {
      return 'clé de rangement ≠ identité portée '
          '${e.identite.courseKey} (E10-08)';
    }
    if (e.identite.mois != mois) {
      return 'mois de stockage ≠ mois de l\'identité (E10-10)';
    }
    out.valides[m.cle] = e;
    out.origine[m.cle] = (entree: e, texte: m.texte);
    final rj = v['rapports'];
    final sp = v['statutsPartants'];
    final bool perte = (rj is List ? rj.length : 0) != e.rapports.length ||
        (v['arriveeGroupes'] != null && e.arriveeGroupes == null) ||
        (sp is Map ? sp.length : 0) != (e.statutsPartants?.length ?? 0);
    if (perte) out.avecPerte.add(m.cle);
    return null;
  }

  // ── File d'attente durable ──────────────────────────────────────────────

  static const Set<String> _kChampsEntiers = <String>{'numReunion', 'numCourse'};
  static const Set<String> _kChampsUniques = <String>{'date'};

  /// Relit la file. Un membre non compris est gardé tel quel ; une file
  /// entièrement illisible est signalée par [fileAttenteIllisible] et n'est
  /// jamais écrasée.
  void _lireFile(String brut) {
    List<MembreJson>? membres;
    try {
      if (jsonDecode(brut) is Map) membres = membresObjetJson(brut);
    } catch (_) {
      membres = null;
    }
    if (membres == null) {
      _fileIllisible = true;
      return;
    }
    final nb = <String, int>{};
    for (final m in membres) {
      nb[m.cle] = (nb[m.cle] ?? 0) + 1;
    }
    for (final m in membres) {
      EntreeResultatOfficiel? e;
      if (nb[m.cle] == 1 &&
          defautIdentiteTexte(m.texte,
                  champsEntiers: _kChampsEntiers,
                  champsUniques: _kChampsUniques) ==
              null) {
        try {
          final Object? v = jsonDecode(m.texte);
          if (v is Map) {
            e = EntreeResultatOfficiel.fromJson(Map<String, dynamic>.from(v),
                courseKeyFallback: m.cle);
          }
        } catch (_) {
          e = null;
        }
      }
      // Même règle de concordance que pour un mois.
      if (e != null && e.identite.courseKey == m.cle) {
        _enAttente[m.cle] = e;
        _fileOrigine[m.cle] = (entree: e, texte: m.texte);
      } else {
        _fileIncomprise.add(m);
      }
    }
  }

  /// Écrit la file. `false` si elle n'a pas pu l'être.
  Future<bool> _persisterFile() async {
    if (_fileIllisible) return false;
    try {
      final prefs = await SharedPreferences.getInstance();
      if (_enAttente.isEmpty && _fileIncomprise.isEmpty) {
        // Existence testée SUR LE STOCKAGE, jamais dans le cache.
        if (!await PrefsCoherence.instance
            .contientSurStockage(kResultatOfficielPendingKey)) {
          return true;
        }
        return PrefsCoherence.instance.ecrire(() => prefs.remove(kResultatOfficielPendingKey));
      }
      final sb = StringBuffer('{');
      var premier = true;
      void ajouter(String cle, String texte) {
        if (!premier) sb.write(',');
        premier = false;
        sb
          ..write(jsonEncode(cle))
          ..write(':')
          ..write(texte);
      }

      for (final e in _enAttente.entries) {
        final o = _fileOrigine[e.key];
        ajouter(
            e.key,
            o != null && identical(o.entree, e.value)
                ? o.texte
                : jsonEncode(e.value.toJson()));
      }
      for (final m in _fileIncomprise) {
        ajouter(m.cle, m.texte);
      }
      sb.write('}');
      return PrefsCoherence.instance.ecrire(() => prefs.setString(kResultatOfficielPendingKey, sb.toString()));
    } catch (e) {
      derniereErreur = 'file d\'attente : $e';
      return false;
    }
  }

  Future<bool> _mettreEnFile(String cle, EntreeResultatOfficiel entree) =>
      _serialiser(() async {
        _enAttente[cle] = entree;
        return _persisterFile();
      });

  /// Écrit une entrée venue de la file. `false` si elle y reste.
  Future<bool> _rejouerUne(EntreeResultatOfficiel e) async {
    final mois = e.identite.mois;
    final cle = e.identite.courseKey;
    if (mois == null) return false;
    if (_moisProteges.containsKey(mois)) {
      _enAttente.putIfAbsent(cle, () => e);
      return false;
    }
    _enAttente.remove(cle);
    if (_shards[mois]?[cle] != null) {
      // Une entrée est déjà conservée : les règles d'écriture s'appliquent
      // (identique, enrichissement, conflit signalé). Si l'arrivée diffère,
      // la version de la file est d'abord conservée à part avec sa vraie
      // provenance ; `enregistrer` ne la conservera pas une seconde fois.
      final locale = _shards[mois]![cle]!;
      if (locale.porteUneArrivee &&
          e.porteUneArrivee &&
          !_memesGroupes(locale.arriveeGroupes!, e.arriveeGroupes!)) {
        await _conserverDivergence(e,
            provenance: 'file d\'attente',
            motif: 'arrivée en file différente de l\'arrivée conservée '
                '(conflit non arbitré)',
            texteBrut: _fileOrigine[cle]?.texte);
      }
      final r = await enregistrer(entree: e);
      if (r.statut == StatutEcritureResultat.conflitDefinitif) {
        // Le mois reste servi. `enregistrer` a rangé la version de la file
        // dans la conservation séparée : elle quitte alors la file (ni
        // doublon, ni rejeu sans fin). Si la conservation a échoué, elle
        // reste en file, non servie, et le conflit est signalé.
        if (_divergences.pourCle(cle).any((v) =>
            v.signature ==
            'arrivee:${jsonEncode(e.arriveeGroupes)}'
                '|definitive:${e.arriveeDefinitive}')) {
          _fileOrigine.remove(cle);
          return true;
        }
        _enAttente[cle] = e;
        _fileEnConflit.add(cle);
        return false;
      }
      if (r.statut == StatutEcritureResultat.echecEcriture) {
        _enAttente.putIfAbsent(cle, () => e);
        return false;
      }
      _fileOrigine.remove(cle);
      return true;
    }
    // Entrée absente : écrite telle qu'elle a été mise en file.
    if (await _ecrireDansShard(mois, cle, e)) {
      _fileOrigine.remove(cle);
      return true;
    }
    _enAttente[cle] = e;
    return false;
  }

  /// Une entrée attend en file pour cette course : son écriture est retentée
  /// avant toute nouvelle écriture, puis elle quitte la file si elle réussit.
  Future<void> _retenterEnAttente(String mois, String cle) async {
    final attente = _enAttente[cle];
    if (attente == null || _moisProteges.containsKey(mois)) return;
    final enMemoire = _shards[mois]?[cle];
    // Une autre version occupe le mois : conflit, laissé tel quel.
    if (enMemoire != null && !identical(enMemoire, attente)) return;
    if (!await _ecrireDansShard(mois, cle, attente)) return;
    _enAttente.remove(cle);
    _fileOrigine.remove(cle);
    await _serialiser(_persisterFile);
  }

  /// Rejoue la file une fois par processus.
  Future<void> _rejouerFile() async {
    if (_rejeuFileEffectue || _fileIllisible || _enAttente.isEmpty) return;
    _rejeuFileEffectue = true;
    try {
      for (final e in _enAttente.values.toList(growable: false)) {
        await _rejouerUne(e);
      }
      await _serialiser(_persisterFile);
      _signalerIntegrite();
    } catch (e) {
      derniereErreur = 'rejeu de la file : $e';
    }
  }

  /// Range parmi les isolées du mois une version non servie. `false` si elle
  /// y figure déjà.
  bool _isoler(
    String mois, {
    required String cleOrigine,
    required String texte,
    required String motif,
    required String provenance,
  }) {
    final zone = _isolees.putIfAbsent(mois, () => {});
    if (zone.values
        .any((x) => x.cleOrigine == cleOrigine && x.texteBrut == texte)) {
      return false;
    }
    final String cle = _cleIsoleeLibre(cleOrigine,
        (k) => zone.containsKey(k) || (_shards[mois]?.containsKey(k) ?? false));
    zone[cle] = EntreeIsoleeResultat(
        mois: mois,
        cle: cle,
        cleOrigine: cleOrigine,
        provenance: provenance,
        motif: motif,
        texteBrut: texte,
        enveloppee: true);
    return true;
  }

  // ── Lecture d'une course ────────────────────────────────────────────────

  /// L'entrée d'une course, ou `null` si elle n'est pas conservée.
  ///
  /// L'identité est relue DEPUIS la clé fournie ; une clé sans date réelle
  /// rend `null` — aucune entrée n'est devinée par ressemblance.
  EntreeResultatOfficiel? entreePourCourseKey(String courseKey) {
    final identite = IdentiteCoursePmu.depuisCourseKey(courseKey);
    if (identite == null) return null;
    return entreePourIdentite(identite);
  }

  /// L'entrée d'une course désignée par son identité complète.
  EntreeResultatOfficiel? entreePourIdentite(IdentiteCoursePmu identite) {
    final mois = identite.mois;
    if (mois == null) return null;
    final cle = identite.courseKey;
    final e = _shards[mois]?[cle] ?? _enAttente[cle];
    // ★ PC-01 (E10-08) : une donnée officielle n'est jamais servie sous une
    //   identité différente de celle qu'elle porte.
    if (e == null || e.identite != identite) return null;
    return e;
  }

  /// `true` si une entrée exploitable est conservée pour cette course.
  bool contient(String courseKey) =>
      entreePourCourseKey(courseKey)?.estExploitable ?? false;

  // ── Écriture ────────────────────────────────────────────────────────────

  /// Enregistre (ou enrichit) le résultat officiel d'une course.
  ///
  /// Politique d'écriture — chacune des branches est une garantie :
  ///
  ///   • aucune entrée locale            → création ;
  ///   • local provisoire, nouveau déf.  → remplacement (autorisé) ;
  ///   • local et nouveau définitifs, arrivées IDENTIQUES
  ///                                     → fusion des rapports (enrichissement) ;
  ///   • local et nouveau définitifs, arrivées DIFFÉRENTES
  ///                                     → CONFLIT signalé, local conservé ;
  ///   • local définitif, nouveau provisoire
  ///                                     → le fait établi est conservé.
  ///
  /// Dans TOUS les cas, les rapports sont dédupliqués par [empreinteRapport] :
  /// un rapport déjà connu n'est jamais dupliqué, et un rapport déjà connu mais
  /// dont le DIVIDENDE a changé est mis à jour (l'opérateur peut corriger).
  Future<ResultatEcritureResultat> enregistrer({
    required EntreeResultatOfficiel entree,
  }) async {
    await charger();

    final identite = entree.identite;
    if (!identite.estValide) {
      return const ResultatEcritureResultat(
        StatutEcritureResultat.refusee,
        motif: 'identité de course invalide',
      );
    }
    if (!entree.porteUneArrivee && !entree.porteDesRapports) {
      return ResultatEcritureResultat(
        StatutEcritureResultat.refusee,
        courseKey: identite.courseKey,
        motif: 'ni arrivée ni rapport : rien à conserver',
      );
    }

    final mois = identite.mois!;
    final cle = identite.courseKey;
    await _retenterEnAttente(mois, cle);
    final existante = _shards[mois]?[cle] ?? _enAttente[cle];

    late final EntreeResultatOfficiel aEcrire;
    late final StatutEcritureResultat statut;

    if (existante == null) {
      aEcrire = _horodater(entree);
      statut = StatutEcritureResultat.creee;
    } else if (existante.estProvisoire && !entree.estProvisoire) {
      // Provisoire → définitif : remplacement explicitement autorisé.
      aEcrire = _horodater(entree);
      statut = StatutEcritureResultat.provisoireDevenueDefinitive;
    } else if (!existante.estProvisoire && entree.estProvisoire) {
      // Le fait établi prime sur un provisoire : on n'écrase pas l'histoire,
      // mais on récupère les rapports nouveaux (enrichissement sans régression).
      final fusion = _fusionnerRapports(existante, entree);
      if (fusion.ajouts == 0 && fusion.misesAJour == 0) {
        return ResultatEcritureResultat(
          StatutEcritureResultat.identique,
          courseKey: cle,
          motif: 'entrée définitive locale conservée face à un provisoire',
        );
      }
      aEcrire = fusion.entree;
      statut = StatutEcritureResultat.enrichie;
    } else if (existante.porteUneArrivee &&
        entree.porteUneArrivee &&
        !_memesGroupes(existante.arriveeGroupes!, entree.arriveeGroupes!)) {
      // Deux arrivées officielles divergentes : CONFLIT. On signale, on ne
      // tranche pas. L'arrivée locale reste, les rapports nouveaux sont ajoutés
      // (ils ne contredisent pas un fait de course, seulement un dividende).
      final fusion = _fusionnerRapports(existante, entree);
      if (fusion.ajouts > 0 || fusion.misesAJour > 0) {
        aEcrire = fusion.entree;
        await _ecrireDansShard(mois, cle, aEcrire);
      }
      // ★ Arbitrage du 12/12/2026 : la version refusée est gardée à part,
      //   jamais servie. L'entrée conservée et son mois ne sont pas touchés.
      final issue = await _conserverDivergence(entree,
          provenance: 'récupération',
          motif: 'arrivée différente de l\'arrivée conservée '
              '(conflit non arbitré)');
      return ResultatEcritureResultat(
        StatutEcritureResultat.conflitDefinitif,
        courseKey: cle,
        motif: 'arrivées officielles divergentes : '
            '${existante.arriveeGroupes} vs ${entree.arriveeGroupes}'
            '${issue == IssueConservation.echec ? ' — version refusée NON conservée' : ' — version refusée conservée à part'}',
      );
    } else {
      // Même fait de course : fusion des rapports.
      final fusion = _fusionnerRapports(existante, entree);
      if (fusion.ajouts == 0 && fusion.misesAJour == 0) {
        return ResultatEcritureResultat(
          StatutEcritureResultat.identique,
          courseKey: cle,
        );
      }
      aEcrire = fusion.entree;
      statut = StatutEcritureResultat.enrichie;
    }

    final ok = await _ecrireDansShard(mois, cle, aEcrire);
    // ★ PC-01 (LR-07, LR-15) : une écriture échouée ne perd plus l'entrée.
    //   Elle est mise en file durable et rejouée au prochain chargement.
    final bool enFile = ok ? false : await _mettreEnFile(cle, aEcrire);
    return ResultatEcritureResultat(
      ok ? statut : StatutEcritureResultat.echecEcriture,
      courseKey: cle,
      motif: ok
          ? null
          : enFile
              ? 'échec de persistance : entrée conservée en file d\'attente '
                  'durable, rejouée au prochain chargement'
              : 'échec de persistance : entrée conservée en mémoire '
                  'seulement (file d\'attente non écrite)',
    );
  }

  EntreeResultatOfficiel _horodater(EntreeResultatOfficiel e) =>
      EntreeResultatOfficiel(
        identite: e.identite,
        arriveeGroupes: e.arriveeGroupes,
        arriveeDefinitive: e.arriveeDefinitive,
        rapports: e.rapports,
        statutsPartants: e.statutsPartants,
        dateRecuperation: DateTime.now(),
      );

  ({EntreeResultatOfficiel entree, int ajouts, int misesAJour}) _fusionnerRapports(
    EntreeResultatOfficiel existante,
    EntreeResultatOfficiel nouvelle,
  ) {
    final parEmpreinte = <String, RapportPmu>{};
    for (final r in existante.rapports) {
      parEmpreinte[EntreeResultatOfficiel.empreinteRapport(r)] = r;
    }
    var ajouts = 0;
    var misesAJour = 0;
    for (final r in nouvelle.rapports) {
      final cle = EntreeResultatOfficiel.empreinteRapport(r);
      final ancien = parEmpreinte[cle];
      if (ancien == null) {
        parEmpreinte[cle] = r;
        ajouts++;
      } else if (ancien.dividende != r.dividende ||
          ancien.rembourse != r.rembourse) {
        // Le DIVIDENDE est une donnée que l'opérateur peut corriger ; deux
        // rapports de même identité mais de montant différent ne sont pas
        // deux rapports, c'est une correction. On retient la plus récente.
        parEmpreinte[cle] = r;
        misesAJour++;
      }
    }
    final statuts = <int, String>{
      ...?existante.statutsPartants,
      ...?nouvelle.statutsPartants,
    };
    return (
      entree: EntreeResultatOfficiel(
        identite: existante.identite,
        arriveeGroupes: existante.arriveeGroupes ?? nouvelle.arriveeGroupes,
        arriveeDefinitive:
            existante.arriveeDefinitive ?? nouvelle.arriveeDefinitive,
        rapports: List<RapportPmu>.unmodifiable(parEmpreinte.values),
        statutsPartants: statuts.isEmpty ? null : statuts,
        dateRecuperation: DateTime.now(),
      ),
      ajouts: ajouts,
      misesAJour: misesAJour,
    );
  }

  static bool _memesGroupes(List<List<int>> a, List<List<int>> b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i].length != b[i].length) return false;
      for (var j = 0; j < a[i].length; j++) {
        if (a[i][j] != b[i][j]) return false;
      }
    }
    return true;
  }

  /// Écrit réellement l'entrée, en sérialisant les écritures.
  Future<bool> _ecrireDansShard(
    String mois,
    String cle,
    EntreeResultatOfficiel entree,
  ) {
    return _serialiser(() async {
      // ★ PC-01 (E10-13) — AUCUN FAUX SUCCÈS, AUCUN ÉCRASEMENT.
      final String? protege = _moisProteges[mois];
      if (protege != null) {
        dernierEcritureConfirmee = false;
        derniereErreur = 'mois $mois protégé ($protege) : écriture refusée, '
            'contenu d\'origine conservé';
        return false;
      }
      if (entree.identite.courseKey != cle || entree.identite.mois != mois) {
        dernierEcritureConfirmee = false;
        derniereErreur = 'écriture refusée : clé $cle ou mois $mois '
            'incohérent avec ${entree.identite.courseKey}';
        return false;
      }
      if ((_avecPerte[mois]?.contains(cle) ?? false) &&
          !identical(_origine[mois]?[cle]?.entree, entree)) {
        dernierEcritureConfirmee = false;
        derniereErreur = 'écriture refusée : $cle porte des éléments '
            'illisibles qu\'une réécriture effacerait';
        return false;
      }
      _ecarterIsoleeHomonyme(mois, cle);
      _shards.putIfAbsent(mois, () => <String, EntreeResultatOfficiel>{});
      _shards[mois]![cle] = entree;
      final bool persiste = await _persisterShard(mois);
      // ═════════════════════════════════════════════════════════════════════
      //  ★ G.52 — PUBLICATION DU FAIT ÉTABLI : « résultat officiel PERSISTÉ »
      //
      //  ── POURQUOI SEULEMENT SI `persiste` EST VRAI ─────────────────────────
      //
      //  L'entrée vient d'être posée dans `_shards[mois]` — c'est un état
      //  MÉMOIRE, pas une preuve. Seul `_persisterShard(mois)` confirme que le
      //  shard est durable. Publier avant, ou publier sans regarder le retour,
      //  confondrait « en mémoire » avec « écrit » : exactement ce que le
      //  raccordement interdit.
      //
      //  ── CE QUE CETTE PUBLICATION NE FAIT PAS ─────────────────────────────
      //
      //    · elle ne décide RIEN et n'importe aucun module mathématique ;
      //    · elle ne lève jamais : le `bool` rendu ci-dessous est EXACTEMENT
      //      celui d'avant ce raccordement, abonné ou pas.
      // ═════════════════════════════════════════════════════════════════════
      if (persiste) {
        publierResultatOfficielPersiste(
          mois: mois,
          courseKey: cle,
          source: 'L1',
        );
      }
      return persiste;
    });
  }

  /// Une entrée isolée occupe la clé qu'une entrée légitime doit prendre :
  /// elle est conservée dans le même mois sous un nom dérivé, texte intact.
  /// La donnée saine n'est ni bloquée ni écrasée par la donnée incohérente.
  void _ecarterIsoleeHomonyme(String mois, String cle) {
    final isolee = _isolees[mois]?.remove(cle);
    if (isolee == null) return;
    final zone = _isolees[mois]!;
    final String libre = _cleIsoleeLibre(isolee.cleOrigine, zone.containsKey);
    zone[libre] = EntreeIsoleeResultat(
        mois: mois,
        cle: libre,
        cleOrigine: isolee.cleOrigine,
        provenance: isolee.provenance,
        motif: isolee.motif,
        texteBrut: isolee.texteBrut,
        enveloppee: true);
  }

  Future<T> _serialiser<T>(Future<T> Function() action) {
    final resultat = _chaineEcriture.then((_) => action());
    _chaineEcriture = resultat.then<void>((_) {}, onError: (_) {});
    return resultat;
  }

  Future<bool> _persisterShard(String mois) async {
    try {
      if (_moisProteges.containsKey(mois)) {
        dernierEcritureConfirmee = false;
        derniereErreur = 'mois $mois protégé : écriture refusée';
        return false;
      }
      final prefs = await SharedPreferences.getInstance();
      // ★ PC-01 (E10-13) : le texte est composé entrée par entrée. Une entrée
      //   inchangée depuis sa lecture, ou isolée, est réécrite À L'IDENTIQUE.
      final sb = StringBuffer(
          '{"version":$kResultatOfficielFormatVersion,"entrees":{');
      var premier = true;
      void ajouter(String cle, String texte) {
        if (!premier) sb.write(',');
        premier = false;
        sb
          ..write(jsonEncode(cle))
          ..write(':')
          ..write(texte);
      }

      final origine = _origine[mois];
      for (final e in (_shards[mois] ?? const {}).entries) {
        final o = origine?[e.key];
        ajouter(
            e.key,
            o != null && identical(o.entree, e.value)
                ? o.texte
                : jsonEncode(e.value.toJson()));
      }
      for (final i in (_isolees[mois] ?? const {}).values) {
        ajouter(i.cle, i.texteStocke);
      }
      sb.write('}}');
      final ok = await PrefsCoherence.instance.ecrire(() => prefs.setString(cleStockageMois(mois), sb.toString()));
      dernierEcritureConfirmee = ok;
      if (!ok) derniereErreur = 'setString($mois) a rendu false';
      return ok;
    } catch (e) {
      dernierEcritureConfirmee = false;
      derniereErreur = '$e';
      if (kDebugMode) {
        debugPrint('[ResultatOfficielRepo] échec écriture shard $mois: $e');
      }
      return false;
    }
  }

  // ── Sauvegarde / restauration ───────────────────────────────────────────

  /// Exporte TOUS les shards présents sur le stockage.
  ///
  /// Découverte DYNAMIQUE (`enumererClesSurStockage`) : un mois écrit par une
  /// version future est exporté tel quel, sans que ce service ait besoin de le
  /// comprendre. La conservation est SANS LIMITE : rien n'est filtré par date.
  Future<Map<String, dynamic>> exporterPourBackup() async {
    final prefs = await SharedPreferences.getInstance();
    final cles = await enumererClesSurStockage();
    final shards = <String, String>{};
    for (final cle in cles) {
      final v = prefs.getString(cle);
      if (v != null && v.isNotEmpty) shards[cle] = v;
    }
    return <String, dynamic>{
      'version': kResultatOfficielFormatVersion,
      'nbClefs': shards.length,
      'shards': shards,
      'enAttente':
          _enAttente.values.map((e) => e.toJson()).toList(growable: false),
      // ★ PC-01 (LR-18) : ce que la file porte sans être compris suit la
      //   sauvegarde, texte intact.
      if (_fileIncomprise.isNotEmpty)
        'enAttenteNonComprise': <Map<String, String>>[
          for (final m in _fileIncomprise)
            <String, String>{'cle': m.cle, 'texte': m.texte},
        ],
      if (_fileIllisible)
        'fileIllisible': prefs.getString(kResultatOfficielPendingKey),
      if (_divergences.nb > 0) 'divergences': _divergences.exporter(),
    };
  }

  /// Restaure depuis une sauvegarde.
  ///
  /// Règle identique à celle des arrivées : un fait local est PRÉSERVÉ. On
  /// n'ajoute que les courses ABSENTES ; une divergence est comptée, jamais
  /// arbitrée. Un shard indécodable est COMPTÉ et IGNORÉ — jamais substitué.
  Future<ResultatRestaurationResultats> restaurerDepuisBackup(
    Map<String, dynamic> backup,
  ) async {
    try {
      await charger();
      final brut = backup['shards'];
      if (brut is! Map) {
        return ResultatRestaurationResultats.echec('clé "shards" absente');
      }
      var lus = 0;
      var illisibles = 0;
      var ajoutees = 0;
      var doublons = 0;
      var isolees = 0;
      final conflits = <String>[];
      final moisTouches = <String>{};
      final moisBloques = <String>{};
      var divergencesNonConservees = 0;

      for (final entry in brut.entries) {
        final cle = '${entry.key}';
        final mois = moisDepuisCleStockage(cle);
        if (mois == null) {
          illisibles++;
          continue;
        }
        final contenu = entry.value;
        if (contenu is! String || contenu.isEmpty) {
          illisibles++;
          continue;
        }
        if (_moisProteges.containsKey(mois)) {
          // Le mois local est illisible : on n'y écrit rien.
          moisBloques.add(mois);
          continue;
        }
        final lecture = _lireShard(contenu, mois);
        if (lecture == null) {
          illisibles++;
          // Un mois illisible de la SAUVEGARDE est ignoré, pas inventé : il
          // reste dans le fichier de sauvegarde, et l'écrire ici bloquerait
          // ensuite toute écriture légitime de ce mois.
          continue;
        }
        lus++;
        _shards.putIfAbsent(mois, () => <String, EntreeResultatOfficiel>{});
        _origine.putIfAbsent(mois, () => {});
        for (final e in lecture.valides.entries) {
          final locale = _shards[mois]![e.key];
          if (locale == null) {
            _ecarterIsoleeHomonyme(mois, e.key);
            _shards[mois]![e.key] = e.value;
            _origine[mois]![e.key] = lecture.origine[e.key]!;
            if (lecture.avecPerte.contains(e.key)) {
              _avecPerte.putIfAbsent(mois, () => <String>{}).add(e.key);
            }
            ajoutees++;
            moisTouches.add(mois);
            continue;
          }
          final memeArrivee = locale.porteUneArrivee && e.value.porteUneArrivee
              ? _memesGroupes(locale.arriveeGroupes!, e.value.arriveeGroupes!)
              : locale.arriveeGroupes == e.value.arriveeGroupes;
          if (memeArrivee) {
            final fusion = _fusionnerRapports(locale, e.value);
            if (fusion.ajouts > 0 || fusion.misesAJour > 0) {
              if (_avecPerte[mois]?.contains(e.key) ?? false) {
                // Réécrire appauvrirait l'entrée locale : on la laisse.
                conflits.add(e.key);
                continue;
              }
              _shards[mois]![e.key] = fusion.entree;
              moisTouches.add(mois);
            } else {
              doublons++;
            }
          } else {
            // Divergence : la locale reste seule servie, son mois n'est pas
            // écrit, le conflit est nommé. La version de la sauvegarde est
            // gardée À PART, jamais servie (arbitrage du 12/12/2026).
            conflits.add(e.key);
            final issue = await _conserverDivergence(e.value,
                provenance: kProvenanceSauvegarde,
                motif: 'arrivée de la sauvegarde différente de l\'arrivée '
                    'locale (conflit non arbitré)',
                texteBrut: lecture.origine[e.key]?.texte);
            if (issue == IssueConservation.echec) divergencesNonConservees++;
          }
        }
        // ★ PC-01 (E10-08) : une entrée incohérente de la sauvegarde n'est
        //   ni servie, ni réattribuée, ni perdue. Elle rejoint la zone
        //   isolée du mois, texte intact, sans toucher aux entrées saines.
        for (final iso in lecture.isolees.values) {
          final String provenance = !iso.enveloppee
              ? kProvenanceSauvegarde
              : iso.provenance.contains(kProvenanceSauvegarde)
                  ? iso.provenance
                  : '${iso.provenance}, via $kProvenanceSauvegarde';
          if (_isoler(mois,
              cleOrigine: iso.cleOrigine,
              texte: iso.texteBrut,
              motif: iso.motif,
              provenance: provenance)) {
            isolees++;
            moisTouches.add(mois);
          }
        }
      }

      var nonEcrits = 0;
      for (final mois in moisTouches) {
        if (!await _persisterShard(mois)) nonEcrits++;
      }
      nonEcrits += moisBloques.length + divergencesNonConservees;
      // Versions divergentes déjà conservées dans la sauvegarde : reprises
      // telles quelles, sans doublon, toujours non servies.
      await _divergences.restaurer(backup['divergences']);

      // ★ PC-01 (LR-08) : la file d'attente de la sauvegarde est reprise.
      //   Avant, elle était exportée mais jamais relue.
      final fileSauvegarde = backup['enAttente'];
      if (fileSauvegarde is List && fileSauvegarde.isNotEmpty) {
        for (final item in fileSauvegarde) {
          if (item is! Map) continue;
          EntreeResultatOfficiel? e;
          try {
            e = EntreeResultatOfficiel.fromJson(
                Map<String, dynamic>.from(item),
                courseKeyFallback: '');
          } catch (_) {
            e = null;
          }
          if (e == null) continue;
          if (await _rejouerUne(e)) ajoutees++;
        }
        await _serialiser(_persisterFile);
      }
      final nonComprise = backup['enAttenteNonComprise'];
      if (nonComprise is List && nonComprise.isNotEmpty) {
        var ajout = false;
        for (final item in nonComprise) {
          if (item is! Map) continue;
          final cle = item['cle'];
          final texte = item['texte'];
          if (cle is! String || texte is! String || texte.isEmpty) continue;
          try {
            jsonDecode(texte);
          } catch (_) {
            continue; // pas un texte JSON : l'écrire corromprait la file
          }
          if (_fileIncomprise.any((m) => m.cle == cle && m.texte == texte)) {
            continue;
          }
          _fileIncomprise.add(MembreJson(cle, texte));
          ajout = true;
        }
        if (ajout && !await _serialiser(_persisterFile)) nonEcrits++;
      }
      _signalerIntegrite();

      return ResultatRestaurationResultats(
        succes: true,
        shardsLus: lus,
        shardsIllisibles: illisibles,
        entreesAjoutees: ajoutees,
        entreesDejaPresentes: doublons,
        conflits: conflits,
        moisNonEcrits: nonEcrits,
        entreesIsolees: isolees,
      );
    } catch (e) {
      return ResultatRestaurationResultats.echec('$e');
    }
  }

  /// Efface tout (réservé aux tests et à la réinitialisation EXPLICITE).
  ///
  /// ⚠️ N'est appelé par AUCUN chemin de production : ce repository ne purge
  ///    jamais rien de lui-même (§11 du mandat).
  Future<void> viderPourTest() async {
    final prefs = await SharedPreferences.getInstance();
    final cles = await enumererClesSurStockage();
    for (final cle in cles) {
      await PrefsCoherence.instance.ecrire(() => prefs.remove(cle));
    }
    if (await PrefsCoherence.instance
        .contientSurStockage(kResultatOfficielPendingKey)) {
      await PrefsCoherence.instance
          .ecrire(() => prefs.remove(kResultatOfficielPendingKey));
    }
    await _divergences.effacer();
    _shards.clear();
    _enAttente.clear();
    _origine.clear();
    _isolees.clear();
    _avecPerte.clear();
    _moisProteges.clear();
    _fileOrigine.clear();
    _fileIncomprise.clear();
    _fileEnConflit.clear();
    _fileIllisible = false;
    _rejeuFileEffectue = false;
    _charge = false;
    dernierEcritureConfirmee = true;
    derniereErreur = null;
  }

  /// Oublie l'état de chargement (tests uniquement).
  void oublierChargementPourTest() {
    _shards.clear();
    _enAttente.clear();
    _origine.clear();
    _isolees.clear();
    _avecPerte.clear();
    _moisProteges.clear();
    _fileOrigine.clear();
    _fileIncomprise.clear();
    _fileEnConflit.clear();
    _divergences.oublierMemoire();
    _fileIllisible = false;
    _rejeuFileEffectue = false;
    _charge = false;
  }
}

// ─── Résultat de restauration ───────────────────────────────────────────────

/// Bilan d'une restauration. Aucun champ n'est « deviné » : ce qui n'a pas été
/// restauré est COMPTÉ, et les divergences sont NOMMÉES.
class ResultatRestaurationResultats {
  final bool succes;
  final int shardsLus;
  final int shardsIllisibles;
  final int entreesAjoutees;
  final int entreesDejaPresentes;
  final List<String> conflits;
  final int moisNonEcrits;

  /// Entrées incohérentes de la sauvegarde, conservées sans être servies.
  final int entreesIsolees;
  final String? erreur;

  ResultatRestaurationResultats({
    required this.succes,
    this.shardsLus = 0,
    this.shardsIllisibles = 0,
    this.entreesAjoutees = 0,
    this.entreesDejaPresentes = 0,
    this.conflits = const [],
    this.moisNonEcrits = 0,
    this.entreesIsolees = 0,
    this.erreur,
  });

  factory ResultatRestaurationResultats.echec(String erreur) =>
      ResultatRestaurationResultats(succes: false, erreur: erreur);

  bool get aDesConflits => conflits.isNotEmpty;

  @override
  String toString() => 'ResultatRestaurationResultats(succes=$succes, '
      'shardsLus=$shardsLus, illisibles=$shardsIllisibles, '
      'ajoutees=$entreesAjoutees, doublons=$entreesDejaPresentes, '
      'conflits=${conflits.length}, moisNonEcrits=$moisNonEcrits'
      '${entreesIsolees == 0 ? '' : ', isolees=$entreesIsolees'}'
      '${erreur == null ? '' : ', erreur=$erreur'})';
}
