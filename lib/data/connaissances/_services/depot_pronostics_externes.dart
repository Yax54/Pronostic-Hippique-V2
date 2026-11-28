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
  });

  /// `true` seulement si la ligne a réellement été écrite.
  final bool conserve;

  /// Motif lisible par l'appelant : `ecrit`, `doublon`, `fuite_temporelle`,
  /// `invalide`, `depot_indisponible`, `erreur`.
  final String motif;

  final String? empreinte;

  @override
  String toString() => 'ResultatConservation($motif, empreinte=$empreinte)';
}

class DepotPronosticsExternes {
  DepotPronosticsExternes._();
  static final DepotPronosticsExternes instance = DepotPronosticsExternes._();

  static const String kTypeObservation = 'pronostic_externe';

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

    // ── Non-fuite temporelle (§24) : mécanique, jamais statistique ────────
    //
    //   DEUX horodatages, de natures DIFFÉRENTES, sont contrôlés :
    //
    //   1. `publieLe` — instant de publication DÉCLARÉ par la source. Il est
    //      utile mais FALSIFIABLE : une source peut antidater, ou publier une
    //      « cote probable » après coup.
    //
    //   2. `acquisLe` — instant où NOTRE système a réellement obtenu la
    //      donnée. Il est FACTUEL et non falsifiable : c'est lui qui prouve
    //      qu'une connaissance était disponible avant le départ.
    //
    //   Règle appliquée :
    //    • `acquisLe > heureDepart` ⇒ REFUS. La connaissance n'existait pas
    //      avant la course, quel que soit ce que la source prétend. C'est le
    //      contrôle décisif : sans lui, un pronostic récupéré après l'arrivée
    //      pourrait être présenté comme « disponible avant », ce qui
    //      fabriquerait une performance prédictive inexistante.
    //    • `publieLe > heureDepart` ⇒ REFUS également (antidatage détecté).
    //    • Instant de départ INCONNU ⇒ on ne peut pas conclure. La donnée est
    //      conservée, mais marquée `utilisableAvantCourse: false` : elle reste
    //      une connaissance brute, exclue de toute mesure A/B/C ultérieure.
    final DateTime acquisLe = DateTime.now().toUtc();
    final bool departConnu = p.heureDepart != null;

    if (departConnu) {
      if (acquisLe.isAfter(p.heureDepart!)) {
        return const ResultatConservation(
            conserve: false, motif: 'fuite_temporelle');
      }
      if (p.publieLe != null && p.publieLe!.isAfter(p.heureDepart!)) {
        return const ResultatConservation(
            conserve: false, motif: 'fuite_temporelle');
      }
    }
    final bool utilisableAvantCourse = departConnu;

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
        if ((b['reunion'] as num?)?.toInt() != reunion) continue;
        if ((b['course'] as num?)?.toInt() != course) continue;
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
