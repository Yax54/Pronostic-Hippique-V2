/// Conservation des pronostics EXTERNES dans le dépôt de connaissances.
///
/// ═══════════════════════════════════════════════════════════════════════════
///  POURQUOI CE SERVICE EXISTE
///
///  DÉFAUT MESURÉ (rapport de raccordement, §A.5) :
///    • `EquidiaPronostics` et `fetchPronostics` existaient déjà mais
///      `fetchPronostics` n'avait AUCUN appelant produisant en production ;
///    • la conservation se faisait en RAM seule (`PmuProvider._equidiaCache`) :
///      un redémarrage perdait tout ;
///    • `insererPronostic` existait dans l'interface et l'adaptateur, mais
///      n'avait AUCUN producteur : la table `pronostics` restait vide ;
///    • `IaPronosticEngine` ne lisait aucun pronostic externe, et
///      `ZtCourse.pronosticZt` n'était lu que par trois écrans d'affichage.
///
///  CE QUE CE SERVICE FAIT, ET RIEN DE PLUS :
///    1. il CONSERVE un pronostic externe dès qu'il est publié, avec sa
///       provenance, son auteur revendiqué et son horodatage (§18) ;
///    2. il REFUSE un pronostic publié après le départ de la course — cette
///       règle de non-fuite temporelle est mécanique, pas statistique (§24) ;
///    3. il DÉDUPLIQUE sur l'auteur revendiqué, pas sur la plateforme : un
///       pronostic Equidia relayé par le PMU n'est pas deux avis (§18) ;
///    4. il RELIT les pronostics conservés pour une course.
///
///  CE QU'IL NE FAIT PAS — ET NE DOIT JAMAIS FAIRE :
///    • aucun calcul de confrontation, aucune formule, aucun poids ;
///    • aucune écriture dans les 19 poids ni dans un score de critère ;
///    • aucun ajustement du pronostic de l'IA ;
///    • aucune fusion entre fournisseurs.
///
///  La « couche de confrontation » reste à concevoir conjointement (les
///  propositions sont dans `docs/PROPOSITIONS_CONFRONTATION_EXTERNE.md`).
///  Ce service ne fournit que la MATIÈRE première : des connaissances
///  externes réellement conservées, datées et attribuées.
/// ═══════════════════════════════════════════════════════════════════════════
library;

import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';

import '../_adapters/pont_elo.dart';
import '../_core/depot.dart';
import '../_core/identifiants.dart' as ident;
import '../../../utils/entier_identite.dart';

/// Une source externe de pronostic. L'énumération est fermée : ajouter une
/// source est une décision métier, pas un effet de bord technique.
///
/// ★ DISTINCTION FONDAMENTALE — À NE JAMAIS CONFONDRE :
///
///   • [plateformeAcquisition] : OÙ la donnée a été obtenue techniquement.
///   • [auteurRevendique] (porté par [PronosticExterneBrut]) : QUI a réellement
///     produit l'analyse, tel que la source le déclare.
///
///   Ces deux notions ne coïncident pas, et les confondre fabrique une fausse
///   indépendance. MESURE : l'endpoint PMU `/programme/{date}/R{n}/C{n}
///   /pronostics` publie `source: 'DATAHIPPIQUE'` et
///   `signature: 'DATAHIPPIQUE'` (4/4 courses mesurées le 29/11/2026). La
///   plateforme d'acquisition est donc PMU, mais l'AUTEUR est DATAHIPPIQUE.
///
///   L'énumération ci-dessous énumère donc les AUTEURS identifiés, et l'énoncé
///   `pmu` est conservé pour la compatibilité des contenus déjà écrits par des
///   versions antérieures — il n'est plus produit par le chemin corrigé.
enum SourcePronosticExterne {
  /// Auteur réel mesuré sur l'API PMU (source ET signature).
  datahippique('DATAHIPPIQUE'),

  /// ⚠️ Valeur HISTORIQUE : désignait la plateforme d'acquisition, pas un
  ///    auteur. Conservée pour relire les contenus déjà écrits.
  pmu('PMU'),

  /// Aucun auteur Equidia n'a été mesuré : l'appel dit « Equidia » renvoie
  /// DATAHIPPIQUE. Valeur conservée pour ne pas perdre d'anciens contenus.
  equidia('EQUIDIA'),

  /// Aucune acquisition Zone-Turf n'existe. Valeur conservée pour la même
  /// raison, et prête à recevoir un auteur réellement indépendant.
  zoneTurf('ZONE_TURF');

  const SourcePronosticExterne(this.code);
  final String code;

  /// Libellé de la PLATEFORME technique d'obtention, distincte de l'auteur.
  /// Sert à documenter la provenance sans la confondre avec l'analyse.
  String get plateformeAcquisition {
    switch (this) {
      case SourcePronosticExterne.datahippique:
      case SourcePronosticExterne.pmu:
        return 'API_PMU';
      case SourcePronosticExterne.equidia:
      case SourcePronosticExterne.zoneTurf:
        return 'AUCUNE';
    }
  }

  static SourcePronosticExterne? depuisCode(String? c) {
    final String v = (c ?? '').trim().toUpperCase();
    for (final SourcePronosticExterne s in values) {
      if (s.code == v) return s;
    }
    return null;
  }
}

/// Un pronostic externe tel qu'il a été PUBLIÉ, prêt à être conservé.
class PronosticExterneBrut {
  const PronosticExterneBrut({
    required this.source,
    required this.auteurRevendique,
    required this.dateCourse,
    required this.reunion,
    required this.course,
    required this.hippodrome,
    required this.classement,
    required this.publieLe,
    this.heureDepart,
    this.discipline = '',
    this.plateformeAcquisition = '',
  });

  final SourcePronosticExterne source;

  /// OÙ la donnée a été obtenue techniquement (`'API_PMU'`).
  ///
  /// ★ Distinct de [auteurRevendique] : la plateforme d'acquisition n'est PAS
  ///   l'auteur de l'analyse. Si l'appelant ne la fournit pas, la valeur
  ///   déclarée par la source est utilisée — aucune plateforme inventée.
  final String plateformeAcquisition;

  /// Qui revendique le pronostic (« MICHEL PROD HOMME » pour Equidia).
  ///
  /// ★ C'est la clé de l'INDÉPENDANCE. Deux pronostics de même auteur sont le
  ///   MÊME avis, même s'ils sont relayés par deux plateformes. Ne jamais
  ///   dédupliquer sur [source] : c'est précisément l'erreur à éviter (§18).
  final String auteurRevendique;

  /// `AAAA-MM-JJ`.
  final String dateCourse;
  final int reunion;
  final int course;
  final String hippodrome;
  final String discipline;

  /// Numéros de partants, dans l'ordre publié (1 = tête de sélection).
  final List<int> classement;

  /// Instant de PUBLICATION du pronostic, s'il est connu.
  final DateTime? publieLe;

  /// Instant du DÉPART de la course, s'il est connu. Sert au contrôle de
  /// non-fuite temporelle : un pronostic publié après le départ est rejeté.
  final DateTime? heureDepart;
}

/// Résultat d'une tentative de conservation. Aucun échec n'est silencieux.
class ResultatConservation {
  const ResultatConservation({
    required this.conserve,
    required this.motif,
    this.empreinte,
    this.detail = '',
  });

  /// `true` seulement si la ligne a réellement été écrite.
  final bool conserve;

  /// Motif lisible par l'appelant : `ecrit`, `doublon`, `fuite_temporelle`,
  /// `incoherence_horodatage`, `invalide`, `depot_indisponible`, `erreur`.
  final String motif;

  final String? empreinte;

  /// Diagnostic mesuré, quand le motif en demande un (`incoherence_horodatage`).
  /// Jamais renseigné par une supposition : uniquement des valeurs calculées.
  final String detail;

  @override
  String toString() => detail.isEmpty
      ? 'ResultatConservation($motif, empreinte=$empreinte)'
      : 'ResultatConservation($motif, $detail, empreinte=$empreinte)';
}

class DepotPronosticsExternes {
  DepotPronosticsExternes._();
  static final DepotPronosticsExternes instance = DepotPronosticsExternes._();

  static const String kTypeObservation = 'pronostic_externe';

  /// Tolérance TECHNIQUE entre la publication déclarée par la source et notre
  /// instant d'acquisition.
  ///
  /// ★ POURQUOI ELLE EXISTE, ET POURQUOI ELLE EST BORNÉE :
  ///   Une source peut horodater sa publication quelques instants APRÈS que
  ///   notre requête HTTP l'a déjà reçue (propagation, arrondi, secondes).
  ///   Sans tolérance, on refuserait des données parfaitement licites.
  ///
  ///   Mais une tolérance non bornée annulerait le contrôle. Deux minutes est
  ///   un ordre de grandeur INFÉRIEUR à tout intervalle publication→départ
  ///   réel (une publication a lieu des heures avant la course), donc elle ne
  ///   peut pas blanchir un antidatage réel. Elle est DÉCLARÉE ici, et non
  ///   dissimulée dans une condition.
  ///
  ///   ⚠️ ELLE NE SERT QU'AU CONTRÔLE DÉFENSIF d'une publication DÉCLARÉE.
  ///      Elle n'entre PAS dans le calcul de la preuve de non-fuite, qui
  ///      repose exclusivement sur l'instant d'acquisition (voir [conserver]).
  static const Duration kTolerancePublication = Duration(minutes: 2);

  /// Valeur de `preuveTemporelle` : la connaissance a été acquise par notre
  /// système AVANT le départ de la course. Seule preuve non falsifiable.
  static const String kPreuveAcquisitionAvantDepart = 'acquisition_avant_depart';

  /// Valeur de `preuveTemporelle` : l'instant de départ est inconnu, donc
  /// aucune conclusion n'est possible. La donnée est conservée mais NON
  /// utilisable comme base de mesure de performance prédictive.
  static const String kPreuveDepartInconnu = 'depart_inconnu';

  /// Version du format conservé. Permet de relire d'anciens contenus sans
  /// supposer qu'ils ont la forme actuelle.
  static const int kVersionContenu = 1;

  DepotConnaissances? get _depot => PontElo.instance.depotPourSauvegarde;

  /// Conserve un pronostic externe.
  ///
  /// La clé de course suit le mécanisme VALIDÉ (`Identifiants.cleCourse`) :
  /// l'architecture d'identification n'est pas contournée ici.
  Future<ResultatConservation> conserver(PronosticExterneBrut p) async {
    final DepotConnaissances? d = _depot;
    if (d == null) {
      return const ResultatConservation(
          conserve: false, motif: 'depot_indisponible');
    }

    // ── Contrôles d'entrée : rien n'est deviné ni complété ────────────────
    if (p.classement.isEmpty || p.auteurRevendique.trim().isEmpty) {
      return const ResultatConservation(conserve: false, motif: 'invalide');
    }
    if (p.dateCourse.length < 10) {
      return const ResultatConservation(conserve: false, motif: 'invalide');
    }

    // ── Cohérence des horodatages (§24) : mécanique, jamais statistique ───
    //
    //   MESURE PRÉALABLE, ET ELLE CHANGE TOUT (28/11/2026, R1C4) :
    //   l'endpoint `/pronostics` de l'API PMU ne publie AUCUN horodatage de
    //   publication. Ses seules clés racine sont `dateReunion`,
    //   `numeroReunion`, `numeroCourse`, `source`, `signature`, `selection`.
    //   `dateReunion` vaut `1795820400000` = 28/11/2026 00:00 Europe/Paris,
    //   c'est-à-dire minuit du JOUR DE COURSE, pas un instant de publication.
    //
    //   ⇒ `publieLe` est `null` sur 100 % des acquisitions réelles.
    //
    //   ═══════════════════════════════════════════════════════════════════
    //   CE QUE L'UTILISATEUR A CONSTATÉ, ET POURQUOI IL AVAIT RAISON :
    //
    //   Le rapport précédent présentait comme « preuve » ceci :
    //       publication = 2027-12-04  ·  acquisition = 2026-11-28
    //       utilisable = true
    //   C'était une incohérence LOGIQUEMENT IMPOSSIBLE : on ne peut pas
    //   acquérir un an avant la publication. Trois défauts distincts la
    //   rendaient possible, et les trois sont corrigés :
    //
    //   (1) le test fournissait une date de publication FABRIQUÉE, que la
    //       source ne publie pas ;
    //   (2) aucun contrôle ne comparait `publieLe` à `acquisLe` ;
    //   (3) `utilisableAvantCourse` valait `departConnu` seul.
    //
    //   ═══════════════════════════════════════════════════════════════════
    //   ARCHITECTURE RETENUE — UNE PREUVE, DES CONTRÔLES DÉFENSIFS
    //
    //   ★ LA PREUVE (`acquisition_avant_depart`) est l'instant où NOTRE
    //     système a obtenu la donnée, comparé à l'heure de départ. C'est un
    //     FAIT : il vient de notre horloge, la source ne peut ni l'antidater
    //     ni le manipuler. C'est la seule preuve de non-fuite qui ne dépende
    //     d'aucune déclaration extérieure.
    //
    //   ★ LES CONTRÔLES DÉFENSIFS s'appliquent en PLUS, quand la source
    //     déclare malgré tout une publication :
    //       (a) `publieLe` POSTÉRIEUR à `acquisLe` (au-delà de la tolérance
    //           technique bornée) ⇒ REFUS `incoherence_horodatage` ;
    //       (b) `publieLe` POSTÉRIEUR au départ ⇒ REFUS `fuite_temporelle` ;
    //       (c) `acquisLe` POSTÉRIEUR au départ ⇒ REFUS `fuite_temporelle`.
    //
    //   ★ `utilisableAvantCourse` = PREUVE ACQUISE, et rien d'autre.
    //     Il n'exige plus une publication connue : ce serait exiger de la
    //     source une information qu'elle ne publie pas, donc rendre le
    //     drapeau TOUJOURS faux en production — un autre faux résultat.
    //     Il exige que le départ soit connu ET que l'acquisition le précède.
    //
    //   ═══════════════════════════════════════════════════════════════════
    //   CE QUI RESTE INTERDIT, ET LE RESTE :
    //     • aucune formule, aucun poids, aucun score de critère n'est calculé ;
    //     • aucun ajustement du pronostic de l'IA ;
    //     • aucune fusion entre fournisseurs.
    final DateTime acquisLe = DateTime.now().toUtc();
    final bool departConnu = p.heureDepart != null;
    final bool publicationConnue = p.publieLe != null;

    // (a) Incohérence : acquisition ANTÉRIEURE à la publication déclarée.
    if (publicationConnue) {
      final Duration avance = p.publieLe!.difference(acquisLe);
      if (avance > kTolerancePublication) {
        return ResultatConservation(
          conserve: false,
          motif: 'incoherence_horodatage',
          // Diagnostic non ambigu, mesuré en secondes.
          detail: 'acquis ${avance.inSeconds}s avant la publication declaree',
        );
      }
    }

    if (departConnu) {
      // (c) et (b) : non-fuite temporelle par rapport au départ.
      if (acquisLe.isAfter(p.heureDepart!)) {
        return const ResultatConservation(
            conserve: false, motif: 'fuite_temporelle');
      }
      if (publicationConnue && p.publieLe!.isAfter(p.heureDepart!)) {
        return const ResultatConservation(
            conserve: false, motif: 'fuite_temporelle');
      }
    }

    // ★ LA PREUVE : l'acquisition a-t-elle eu lieu AVANT le départ ?
    //   `acquisLe.isAfter(depart)` a déjà été refusé ci-dessus, donc ici la
    //   condition se réduit à « départ connu ». Elle est écrite en toutes
    //   lettres pour que la preuve reste lisible et vérifiable.
    final bool acquiseAvantDepart =
        departConnu && !acquisLe.isAfter(p.heureDepart!);
    final bool utilisableAvantCourse = acquiseAvantDepart;
    final String preuveTemporelle = acquiseAvantDepart
        ? kPreuveAcquisitionAvantDepart
        : kPreuveDepartInconnu;

    final String contenu = jsonEncode(<String, Object?>{
      'version': kVersionContenu,
      // ★ DEUX CHAMPS DISTINCTS, JAMAIS CONFONDUS :
      //   `auteur`      = QUI a produit l'analyse ('DATAHIPPIQUE').
      //   `plateforme`  = OÙ elle a été obtenue techniquement ('API_PMU').
      //   Les fusionner fabriquerait une indépendance inexistante.
      'auteur': p.auteurRevendique.trim().toUpperCase(),
      'plateforme': p.plateformeAcquisition.trim().isNotEmpty
          ? p.plateformeAcquisition.trim().toUpperCase()
          : p.source.plateformeAcquisition,
      // Conservé pour la compatibilité de lecture des contenus antérieurs.
      'source': p.source.code,
      'auteurRevendique': p.auteurRevendique.trim().toUpperCase(),
      'classement': p.classement,
      'publieLe': p.publieLe?.toUtc().toIso8601String(),
      // Instant d'ACQUISITION réel : factuel, non falsifiable, conservé pour
      // que toute mesure ultérieure puisse vérifier la disponibilité réelle.
      'acquisLe': acquisLe.toIso8601String(),
      'heureDepart': p.heureDepart?.toUtc().toIso8601String(),
      // ★ LA PREUVE DE NON-FUITE, nommée et conservée avec la donnée.
      //   `acquisition_avant_depart` = notre horloge, fait non falsifiable.
      //   `depart_inconnu`           = aucune conclusion possible.
      'preuveTemporelle': preuveTemporelle,
      // `false` ⇒ la connaissance ne peut PAS servir de base à une mesure de
      // performance prédictive (départ inconnu). Elle reste conservée.
      'utilisableAvantCourse': utilisableAvantCourse,
      'discipline': p.discipline.trim().toUpperCase(),
      'hippodrome': p.hippodrome.trim().toUpperCase(),
      'reunion': p.reunion,
      'course': p.course,
      'dateCourse': p.dateCourse.substring(0, 10),
    });

    // ── Empreinte : idempotence ET indépendance ──────────────────────────
    //
    //   L'empreinte porte sur (auteur, course, classement) — PAS sur la source.
    //   Conséquence voulue : le même classement du même auteur relayé par deux
    //   plateformes produit la MÊME empreinte, donc UNE seule ligne. C'est la
    //   traduction mécanique de « un Equidia relayé par PMU n'est pas deux
    //   avis indépendants ».
    final String empreinte = _empreinte(
      auteur: p.auteurRevendique,
      dateCourse: p.dateCourse,
      reunion: p.reunion,
      course: p.course,
      classement: p.classement,
    );

    try {
      final bool ecrit = await d.insererPronostic(
        empreinte: empreinte,
        contenu: contenu,
        dateCourse: p.dateCourse.substring(0, 10),
        cleCourse: _cleCourse(p),
      );
      return ResultatConservation(
        conserve: ecrit,
        motif: ecrit ? 'ecrit' : 'doublon',
        empreinte: empreinte,
      );
    } catch (e) {
      if (kDebugMode) debugPrint('[PronosticsExternes] écriture : $e');
      return const ResultatConservation(conserve: false, motif: 'erreur');
    }
  }

  /// Relit les pronostics conservés pour une course donnée.
  ///
  /// Rend une liste vide si aucune source n'a publié : l'absence est un état
  /// normal et ne doit jamais bloquer l'IA interne.
  Future<List<Map<String, Object?>>> pourCourse({
    required String dateCourse,
    required int reunion,
    required int course,
  }) async {
    final DepotConnaissances? d = _depot;
    if (d == null) return const <Map<String, Object?>>[];
    try {
      // ★ LECTURE DANS LA TABLE `pronostics`, pas dans `observations`.
      //   DÉFAUT MESURÉ : j'écrivais dans `pronostics` (via
      //   `insererPronostic`) et je relisais dans `observations`. La table
      //   `pronostics` n'avait AUCUN lecteur : l'écriture était un cul-de-sac.
      //   Le lecteur `chargerPronosticsParDate` comble ce trou.
      final contenus = await d.chargerPronosticsParDate(dateCourse);
      final out = <Map<String, Object?>>[];
      for (final c in contenus) {
        if (c.isEmpty) continue;
        dynamic b;
        try {
          b = jsonDecode(c);
        } catch (_) {
          continue;
        }
        if (b is! Map) continue;
        if ('${b['dateCourse'] ?? ''}' != dateCourse.substring(0, 10)) {
          continue;
        }
        // ★ É10 renforcée / PC-01 (E10-11, E10-R1) : comparaison STRICTE.
        //   Avant, `7.5` était tronqué en 7 et la ligne servie pour R7.
        if (defautIdentiteTexte(c,
                champsEntiers: const <String>{'reunion', 'course'},
                champsUniques: const <String>{'dateCourse'}) !=
            null) {
          continue;
        }
        if (entierIdentiteStrict(b['reunion']) != reunion) continue;
        if (entierIdentiteStrict(b['course']) != course) continue;
        out.add(<String, Object?>{
          for (final e in b.entries) '${e.key}': e.value,
        });
      }
      return out;
    } catch (e) {
      if (kDebugMode) debugPrint('[PronosticsExternes] lecture : $e');
      return const <Map<String, Object?>>[];
    }
  }

  /// Empreinte d'indépendance : (auteur revendiqué, course, classement).
  ///
  /// Volontairement **sans la source** : c'est ce qui empêche un même avis
  /// relayé deux fois de compter double.
  static String _empreinte({
    required String auteur,
    required String dateCourse,
    required int reunion,
    required int course,
    required List<int> classement,
  }) {
    final String base = <String>[
      auteur.trim().toUpperCase(),
      dateCourse.length >= 10 ? dateCourse.substring(0, 10) : dateCourse,
      'R$reunion',
      'C$course',
      classement.join(','),
    ].join('|');
    final String h = sha256.convert(utf8.encode(base)).toString();
    return 'pe_${h.substring(0, 24)}';
  }

  /// Clé de course : mécanisme VALIDÉ, jamais réimplémenté localement.
  static String? _cleCourse(PronosticExterneBrut p) {
    try {
      return ident.cleCourse(
        dateCourse: p.dateCourse,
        reunion: p.reunion,
        course: p.course,
        hippodrome: p.hippodrome,
      );
    } catch (_) {
      return null;
    }
  }
}
