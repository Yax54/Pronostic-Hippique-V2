// ═══════════════════════════════════════════════════════════════════════════
//  §8.4 — MAGASIN DE LA CALIBRATION — PERSISTANCE, RESTAURATION,
//         CONSERVATION DU DERNIER ÉTAT VALIDE, JOURNALISATION
//
//  ── POURQUOI CE FICHIER EXISTE ─────────────────────────────────────────────
//
//  Le module `recherche/recalibration_dynamique.dart` est PUR : il CALCULE un
//  objet de calibration daté. Il n'écrit rien et ne lit rien. Ce fichier-ci
//  est la seule partie qui TOUCHE AU DISQUE, et il ne fait que cela :
//
//    · PERSISTER l'objet courant (une seule clé, un seul blob) ;
//    · le RESTAURER au démarrage — ou, s'il est illisible, rendre un état
//      déclaré « non restauré » plutôt qu'un objet inventé ;
//    · CONSERVER LE DERNIER ÉTAT VALIDE : un objet illisible ou d'un schéma
//      inconnu n'écrase JAMAIS celui qui était là, et n'est JAMAIS servi ;
//    · JOURNALISER chaque décision (acceptée, refusée, illisible) dans une
//      trace bornée qui survit au redémarrage.
//
//  ── CE QUE CE MAGASIN NE FAIT PAS ──────────────────────────────────────────
//
//  • Il n'applique RIEN. Aucun moteur, aucun écran, aucun seuil ne lit ces
//    paramètres aujourd'hui : le branchement dans les outils du BLOC 2 est du
//    §12, pas d'ici. Ce magasin ne modifie donc AUCUN pronostic, AUCUN poids.
//  • Il ne remplace PAS les paramètres livrés de Fable. L'objet initial reste
//    `kParametresInitiaux` ; ce magasin conserve ÉVENTUELLEMENT un objet
//    réestimé À CÔTÉ, avec son drapeau d'origine. On peut donc toujours dire
//    ce qui est servi.
//  • Il n'entre PAS dans l'apprentissage cumulatif V6 : la fenêtre de
//    recalibration probabiliste (≥ 2 000 courses, plancher d'EFFECTIF) et la
//    durée de l'apprentissage V6 (SANS LIMITE) sont deux choses distinctes.
// ═══════════════════════════════════════════════════════════════════════════

import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'recherche/recalibration_dynamique.dart';

/// Clé `SharedPreferences` de l'objet de calibration courant.
///
/// ⚠️ Déclarée ICI et NULLE PART AILLEURS. Deux déclarations d'une même clé
///    rendraient possible une divergence silencieuse entre deux écritures.
///    Elle est inscrite au périmètre de réinitialisation complète
///    (`BackupService._toutesLesCles`) : sans cela, une « réinitialisation
///    complète » laisserait survivre une calibration, ce qui serait faux.
const String kClePrefsCalibration = 'ia_calibration_v1';

/// Clé `SharedPreferences` du JOURNAL des décisions de recalibration.
///
/// Bornée en nombre d'entrées : un journal qui grossit sans fin est un défaut
/// de stockage, pas une qualité d'audit.
const String kClePrefsCalibrationJournal = 'ia_calibration_journal_v1';

/// Nombre maximal d'entrées conservées dans le journal de calibration.
const int kMaxEntreesJournalCalibration = 100;

/// Ce que le magasin a trouvé sur le disque à la restauration.
enum EtatRestaurationCalibration {
  /// Rien n'était persisté : installation neuve, ou après réinitialisation.
  /// Ce n'est PAS une anomalie — c'est le cas normal d'un premier démarrage.
  absent,

  /// Un objet valide a été relu. C'est le seul état qui SERVIRA l'objet relu.
  restaure,

  /// Un contenu existait mais était illisible, d'un schéma inconnu, ou
  /// incohérent. L'objet n'est PAS servi ; les paramètres livrés de Fable
  /// restent seuls en vigueur, et l'anomalie est journalisée.
  ///
  /// ⚠️ C'est la traduction du « conserver le dernier état valide » : ici,
  ///    comme rien n'a jamais été écrit de valide, le dernier état valide EST
  ///    l'état livré.
  illisible,
}

/// Le résultat d'une restauration : l'état constaté, l'objet éventuel, et le
/// motif exact quand rien n'a pu être restauré.
class RestaurationCalibration {
  const RestaurationCalibration({
    required this.etat,
    this.objet,
    this.motif,
  });

  final EtatRestaurationCalibration etat;

  /// Non nul seulement quand [etat] vaut [EtatRestaurationCalibration.restaure].
  final ObjetCalibrationDate? objet;

  /// Motif lisible de l'échec, quand il y en a un.
  final String? motif;

  bool get aRestaure => etat == EtatRestaurationCalibration.restaure;

  @override
  String toString() =>
      'RestaurationCalibration(${etat.name}'
      '${motif == null ? '' : ', $motif'})';
}

/// Une entrée du journal des décisions de recalibration.
class EntreeJournalCalibration {
  const EntreeJournalCalibration({
    required this.date,
    required this.decision,
    required this.detail,
    this.origine,
    this.dateMesureObjet,
  });

  /// Date à laquelle la DÉCISION a été prise.
  final DateTime date;

  /// `acceptee`, `refusee`, `illisible`, `restauree`, `perimee`…
  final String decision;

  /// Détail lisible — jamais un objet, toujours du texte, pour que le journal
  /// survive à n'importe quelle version du modèle.
  final String detail;

  /// Origine de l'objet concerné, quand il y en a un.
  final String? origine;

  /// Date de mesure de l'objet concerné, quand il y en a un.
  final DateTime? dateMesureObjet;

  Map<String, dynamic> toJson() => <String, dynamic>{
        'date': date.toIso8601String(),
        'decision': decision,
        'detail': detail,
        'origine': origine,
        'dateMesureObjet': dateMesureObjet?.toIso8601String(),
      };

  static EntreeJournalCalibration? depuisJson(Object? brut) {
    if (brut is! Map) return null;
    final DateTime? date = DateTime.tryParse('${brut['date'] ?? ''}');
    final Object? decision = brut['decision'];
    final Object? detail = brut['detail'];
    if (date == null || decision is! String || detail is! String) return null;
    return EntreeJournalCalibration(
      date: date,
      decision: decision,
      detail: detail,
      origine: brut['origine'] as String?,
      dateMesureObjet: DateTime.tryParse('${brut['dateMesureObjet'] ?? ''}'),
    );
  }

  @override
  String toString() => 'EntreeJournalCalibration(${date.toIso8601String()}, '
      '$decision, $detail)';
}

/// Le magasin : persistance, restauration, journalisation de la calibration.
///
/// ⚠️ Aucune horloge n'est lue pour CALCULER : `DateTime.now()` n'apparaît que
///    pour dater une ÉCRITURE ou une entrée de journal, jamais pour produire
///    une grandeur de calibration.
class MagasinCalibration {
  MagasinCalibration(this._prefs);

  final SharedPreferences _prefs;

  static Future<MagasinCalibration> ouvrir() async =>
      MagasinCalibration(await SharedPreferences.getInstance());

  // ── RESTAURATION ─────────────────────────────────────────────────────────

  /// Lit l'objet persisté, s'il y en a un, et DIT ce qu'il a trouvé.
  ///
  /// ⚠️ Ne lève jamais, et ne fabrique jamais d'objet. Un contenu illisible
  ///    rend [EtatRestaurationCalibration.illisible] avec son motif : c'est
  ///    cette distinction que « conserver le dernier état valide » suppose.
  RestaurationCalibration restaurer() {
    final String? brut = _prefs.getString(kClePrefsCalibration);
    if (brut == null || brut.isEmpty) {
      return const RestaurationCalibration(
          etat: EtatRestaurationCalibration.absent);
    }
    final Object? decode;
    try {
      decode = jsonDecode(brut);
    } catch (e) {
      return RestaurationCalibration(
        etat: EtatRestaurationCalibration.illisible,
        motif: 'JSON invalide : $e',
      );
    }
    final ObjetCalibrationDate? objet = ObjetCalibrationDate.depuisJson(decode);
    if (objet == null) {
      return const RestaurationCalibration(
        etat: EtatRestaurationCalibration.illisible,
        motif: 'objet incohérent, schéma inconnu, ou paramètres invalides',
      );
    }
    return RestaurationCalibration(
      etat: EtatRestaurationCalibration.restaure,
      objet: objet,
    );
  }

  /// L'objet persisté, ou `null` s'il est absent ou illisible.
  ///
  /// ⚠️ Rendre `null` est le comportement VOULU : aucun appelant ne doit
  ///    recevoir un objet de remplacement qu'il prendrait pour une mesure.
  ObjetCalibrationDate? lire() => restaurer().objet;

  // ── PERSISTANCE ──────────────────────────────────────────────────────────

  /// Persiste [objet] — SEULEMENT s'il est cohérent.
  ///
  /// Rend `true` uniquement si l'écriture a été acceptée par le support ET
  /// relue à l'identique. Un appelant qui ignorerait ce retour pourrait croire
  /// à une persistance qui n'a pas eu lieu.
  ///
  /// ⚠️ CONSERVATION DU DERNIER ÉTAT VALIDE : un objet incohérent est REFUSÉ
  ///    avant toute écriture, si bien que le contenu précédent — qui était
  ///    valide — reste intact sur le disque. On n'écrase jamais un état valide
  ///    par un état qu'on n'a pas su valider.
  Future<bool> enregistrer(ObjetCalibrationDate objet) async {
    if (!objet.parametres.estCoherent) {
      if (kDebugMode) {
        debugPrint('[Calibration] ⚠️ écriture REFUSÉE : paramètres '
            'incohérents. Le dernier état valide est conservé.');
      }
      return false;
    }
    try {
      final bool ok = await _prefs.setString(
          kClePrefsCalibration, jsonEncode(objet.toJson()));
      if (!ok) return false;
      // Confirmation par RELECTURE : le cache mémoire du support peut différer
      // du stockage réel.
      await _prefs.reload();
      final ObjetCalibrationDate? relu = lire();
      return relu != null &&
          relu.dateMesure == objet.dateMesure &&
          relu.empreintePonderations == objet.empreintePonderations &&
          relu.parametres.beta == objet.parametres.beta;
    } catch (e) {
      if (kDebugMode) {
        debugPrint('[Calibration] ⚠️ écriture en échec : $e');
      }
      return false;
    }
  }

  /// Efface l'objet persisté. Utilisé par la réinitialisation complète.
  Future<bool> effacer() async {
    try {
      return await _prefs.remove(kClePrefsCalibration);
    } catch (_) {
      return false;
    }
  }

  // ── JOURNALISATION ───────────────────────────────────────────────────────

  /// Toutes les entrées du journal, de la plus ancienne à la plus récente.
  List<EntreeJournalCalibration> lireJournal() {
    final List<String>? brut = _prefs.getStringList(kClePrefsCalibrationJournal);
    if (brut == null) return const <EntreeJournalCalibration>[];
    final List<EntreeJournalCalibration> out = <EntreeJournalCalibration>[];
    for (final String ligne in brut) {
      try {
        final EntreeJournalCalibration? e =
            EntreeJournalCalibration.depuisJson(jsonDecode(ligne));
        if (e != null) out.add(e);
      } catch (_) {
        // Une ligne illisible est ÉCARTÉE, jamais convertie en entrée
        // inventée : un journal qui invente ses propres lignes ne prouve rien.
      }
    }
    return out;
  }

  /// Ajoute une entrée au journal, en le bornant à
  /// [kMaxEntreesJournalCalibration].
  ///
  /// Rend `true` si l'écriture a été acceptée et relue.
  Future<bool> journaliser({
    required String decision,
    required String detail,
    DateTime? date,
    String? origine,
    DateTime? dateMesureObjet,
  }) async {
    final EntreeJournalCalibration entree = EntreeJournalCalibration(
      date: date ?? DateTime.now(),
      decision: decision,
      detail: detail,
      origine: origine,
      dateMesureObjet: dateMesureObjet,
    );
    final List<String> courant =
        List<String>.from(_prefs.getStringList(kClePrefsCalibrationJournal) ??
            const <String>[]);
    courant.add(jsonEncode(entree.toJson()));
    // Borne : on retire les PLUS ANCIENNES. Une entrée illisible compte dans
    // la borne aussi — sinon un journal corrompu grossirait sans fin.
    while (courant.length > kMaxEntreesJournalCalibration) {
      courant.removeAt(0);
    }
    try {
      final bool ok =
          await _prefs.setStringList(kClePrefsCalibrationJournal, courant);
      if (!ok) return false;
      await _prefs.reload();
      return (_prefs.getStringList(kClePrefsCalibrationJournal) ?? const <String>[])
              .length ==
          courant.length;
    } catch (_) {
      return false;
    }
  }
}
