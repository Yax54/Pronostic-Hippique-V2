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
import '../services/prefs_coherence.dart';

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

/// ★★ G.69 — ANOMALIE 6 : LA BARRIÈRE DE GÉNÉRATION, LUE **À L'ÉCRITURE**.
///
/// ══ LE DÉFAUT MESURÉ QUE CE TYPE FERME ═══════════════════════════════════
///
/// La barrière de réinitialisation/restauration n'était consultée qu'AVANT le
/// lancement de la recalibration (`resetEnCours()` dans le gestionnaire), au
/// moment de la notification. Or le calcul est LONG (lecture du corpus,
/// estimation de β, ajustement des sept recalages Platt) : une
/// réinitialisation peut s'ouvrir et se refermer **pendant** ce calcul, sans
/// jamais être vue.
///
/// Conséquence mesurée : un résultat calculé sur un état ABOLI était ensuite
/// persisté sous la clé `ia_calibration_v1` — donc une calibration effacée
/// RÉAPPARAISSAIT, ou un état restauré était REMPLACÉ par un calcul qui lui
/// était antérieur. C'est exactement « interdire toute publication ou
/// persistance tardive d'un calcul appartenant à un état antérieur à la
/// réinitialisation ».
///
/// ══ POURQUOI ICI, ET PAS SEULEMENT DANS LE GESTIONNAIRE ════════════════
///
/// Le gestionnaire de déclenchement n'est PAS le seul écrivain du magasin :
/// `executerRecalibration()` de `service_recalibration_dynamique.dart` est
/// appelé directement par le laboratoire et par les tests, et il écrit aussi.
/// Placer la garde dans le seul gestionnaire laisserait donc tous les autres
/// chemins ouverts.
///
/// Le magasin est l'unique point par lequel TOUTE persistance de calibration
/// passe. Y placer la garde, et la lire au premier statement de `enregistrer()`
/// et de `journaliser()`, c'est garantir qu'AUCUNE écriture née dans une
/// génération antérieure ne peut aboutir — quelle que soit la porte d'entrée,
/// et quel que soit le temps écoulé depuis le début du calcul.
///
/// ⚠️ Aucune exception n'est levée : un refus rend `false`, ce que les
///    appelants savent déjà distinguer (le contrat de `enregistrer()` est
///    « rend `true` uniquement si l'écriture a été acceptée ET relue »).
///    Lever transformerait un refus de barrière en panne, et rendrait un refus
///    indiscernable d'un échec technique — précisément ce que G.69 interdit.
typedef BarriereEcritureCalibration = bool Function();

/// Barrière par défaut : personne ne refuse. C'est le comportement d'un
/// magasin construit sans barrière (aucun refus n'est inventé).
bool _barriereInexistante() => false;

/// Le magasin : persistance, restauration, journalisation de la calibration.
///
/// ⚠️ Aucune horloge n'est lue pour CALCULER : `DateTime.now()` n'apparaît que
///    pour dater une ÉCRITURE ou une entrée de journal, jamais pour produire
///    une grandeur de calibration.
class MagasinCalibration {
  MagasinCalibration(this._prefs, {BarriereEcritureCalibration? ecritureRefusee})
      : _ecritureRefusee = ecritureRefusee ?? _barriereInexistante;

  final SharedPreferences _prefs;

  /// ★★ G.69 — lue AU MOMENT RÉEL DE L'ÉCRITURE, jamais avant.
  ///
  /// ⚠️ C'est un PARAMÈTRE OPTIONNEL : un magasin construit sans elle se
  ///    comporte exactement comme avant (aucun refus inventé), donc aucun
  ///    appelant existant n'est cassé et aucune écriture légitime n'est
  ///    retenue par accident.
  final BarriereEcritureCalibration _ecritureRefusee;

  /// Vrai si la barrière refuse une écriture À CET INSTANT.
  ///
  /// ⚠️ Méthode et non champ : la valeur peut changer entre deux appels, et
  ///    c'est justement la lecture TARDIVE qui protège.
  bool get ecritureRefusee {
    try {
      return _ecritureRefusee();
    } catch (_) {
      // Une barrière qui lèverait ne doit pas transformer un refus en panne ni
      // une écriture interdite en écriture permise : on REFUSE.
      return true;
    }
  }

  static Future<MagasinCalibration> ouvrir({
    BarriereEcritureCalibration? ecritureRefusee,
  }) async =>
      MagasinCalibration(await SharedPreferences.getInstance(),
          ecritureRefusee: ecritureRefusee);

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
    // ★★ G.69 — ANOMALIE 6 : PREMIER STATEMENT, ET SANS `await` AVANT.
    //
    //  ⚠️ L'ORDRE EST DÉCISIF. Un `await` placé avant cette ligne rouvrirait la
    //     fenêtre que la barrière vient fermer : entre le contrôle et
    //     l'écriture, une réinitialisation pourrait s'ouvrir. La lecture est
    //     donc la PREMIÈRE instruction, sur un chemin strictement synchrone.
    //
    //  ⚠️ On refuse AVANT même de regarder la cohérence : un objet incohérent
    //     n'est pas le sujet ici, et refuser pour cause de barrière est un
    //     diagnostic distinct de « objet incohérent ».
    if (ecritureRefusee) {
      if (kDebugMode) {
        debugPrint('[Calibration] ⚠️ écriture REFUSÉE par la barrière de '
            'génération (réinitialisation ou restauration en cours ou '
            'survenue depuis le début du calcul). Le dernier état valide est '
            'conservé.');
      }
      return false;
    }
    if (!objet.parametres.estCoherent) {
      if (kDebugMode) {
        debugPrint('[Calibration] ⚠️ écriture REFUSÉE : paramètres '
            'incohérents. Le dernier état valide est conservé.');
      }
      return false;
    }
    try {
      final bool ok = await PrefsCoherence.instance.ecrire(() => _prefs.setString(
          kClePrefsCalibration, jsonEncode(objet.toJson())));
      if (!ok) return false;
      // Confirmation par RELECTURE : le cache mémoire du support peut différer
      // du stockage réel.
      await PrefsCoherence.instance.reload();
      final ObjetCalibrationDate? relu = lire();
      return relu != null &&
          relu.dateMesure == objet.dateMesure &&
          relu.empreintePonderations == objet.empreintePonderations &&
          relu.parametres.beta == objet.parametres.beta &&
          relu.plattSurBetaPublie == objet.plattSurBetaPublie &&
          relu.gammaReestime == objet.gammaReestime &&
          relu.gammaCourses == objet.gammaCourses &&
          jsonEncode(relu.parametres.toJson()) ==
              jsonEncode(objet.parametres.toJson());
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
      return await PrefsCoherence.instance.ecrire(() => _prefs.remove(kClePrefsCalibration));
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
    // ★★ G.69 — ANOMALIE 6 : LA JOURNALISATION EST AUSSI UNE ÉCRITURE.
    //
    //  ⚠️ Le journal de calibration (`ia_calibration_journal_v1`) est effacé par
    //     la réinitialisation complète (il figure dans `_toutesLesCles`). Y
    //     écrire depuis une génération abolie ferait donc RÉAPPARAÎTRE une clé
    //     effacée, et surtout : laisserait une trace présentant comme « décidée »
    //     une écriture qui a précisément été refusée. C'est le second défaut que
    //     le mandat nomme : « la journalisation ne doit pas confirmer une
    //     écriture qui a été refusée ».
    //
    //  ⚠️ Rend `false` plutôt que de lever : le contrat existant est déjà
    //     « rend `true` si l'écriture a été acceptée et relue ».
    if (ecritureRefusee) {
      if (kDebugMode) {
        debugPrint('[Calibration] ⚠️ journalisation REFUSÉE par la barrière de '
            'génération : aucune entrée n\'est écrite.');
      }
      return false;
    }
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
          await PrefsCoherence.instance.ecrire(() => _prefs.setStringList(kClePrefsCalibrationJournal, courant));
      if (!ok) return false;
      await PrefsCoherence.instance.reload();
      return (_prefs.getStringList(kClePrefsCalibrationJournal) ?? const <String>[])
              .length ==
          courant.length;
    } catch (_) {
      return false;
    }
  }
}
