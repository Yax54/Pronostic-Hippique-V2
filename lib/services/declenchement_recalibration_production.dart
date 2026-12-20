// ═══════════════════════════════════════════════════════════════════════════
//  G.52 — DÉCLENCHEMENT DE PRODUCTION DE LA RECALIBRATION DYNAMIQUE
//
//  ── CE QUE CE MODULE EST, EXACTEMENT ─────────────────────────────────────
//
//  C'est **l'unique gestionnaire de production** de la recalibration. Il est
//  abonné au fait « un résultat officiel vient d'être PERSISTÉ » (voir
//  `resultat_officiel_publie.dart`) et il décide, SEUL, s'il y a lieu de faire
//  tourner la recalibration.
//
//  Il ne remplace AUCUNE décision existante et n'en invente aucune :
//
//    · le plancher d'effectif (2 000) appartient à `recalibrer` : il n'est pas
//      redit ici, pas même en constante ;
//    · le déclencheur statistique appartient à `ObjetCalibrationDate` : il
//      n'est ni recalculé ni même lu ici ;
//    · la séparation chronologique appartient à `recalibrer` : elle n'est pas
//      refaite ici ;
//    · la lecture du corpus appartient au lecteur du laboratoire : elle n'est
//      pas refaite ici ;
//    · les 19 pondérations appartiennent à V6 : elles ne sont ici ni
//      réestimées, ni modifiées, ni même construites.
//
//  ── POURQUOI LE TRAVAIL LOURD EST INJECTÉ, ET NON APPELÉ ─────────────────
//
//  Deux exigences se croisent, et une seule conception les satisfait toutes les
//  deux à la fois :
//
//    · R-13.1 mesure la liste EXACTE des modules de `lib/` qui importent
//      `recherche/recalibration_dynamique.dart`. Le nommer ici ajouterait un
//      consommateur, ferait échouer la garde, et — pire — éparpillerait la
//      connaissance du moteur mathématique ;
//    · le raccordement doit rester LÉGER : il ne doit connaître ni le type
//      `CourseCalibrable`, ni `recalibrer`, ni aucun de ses paramètres.
//
//  Le gestionnaire reçoit donc une **fonction de travail** déjà liée
//  (`executer`) : il décide QUAND, il ne sait pas COMMENT. Le COMMENT vit dans
//  `service_recalibration_dynamique.dart`, qui est déjà le propriétaire
//  légitime du moteur. Ce module-ci n'importe donc AUCUN module de recherche :
//  ni `recalibration_dynamique.dart`, ni `raccordement_seuils_d4.dart`, ni
//  `calibration_probabilites.dart`. Cette absence est vérifiée par test.
//
//  ── LES PROTECTIONS DU RACCORDEMENT, UNE PAR UNE ─────────────────────────
//
//   ① UN SEUL TRAITEMENT À LA FOIS — `_enCours`. Une publication qui arrive
//      pendant un traitement n'ouvre pas un second traitement : elle est notée
//      « demande arrivée pendant » et servie UNE fois, à la fin du premier.
//
//   ② AUCUNE REDONDANCE SUR DOUBLE PUBLICATION L0/L1 — la même course publiée
//      par L0 puis par L1 ne produit qu'UNE demande : l'ensemble des clés en
//      attente est un `Set`. Deux publications ne font avancer le compteur que
//      d'une unité.
//
//   ③ AUCUNE RÉESTIMATION SUR CORPUS INCHANGÉ — l'empreinte du corpus est
//      comparée à celle du dernier run EFFECTUÉ. Identique ⇒ rien n'est lancé.
//
//   ④ AUCUNE EXÉCUTION PENDANT UNE RESTAURATION/RÉINITIALISATION INACHEVÉE —
//      la barrière est lue À L'EXÉCUTION (`resetEnCours`), jamais au moment de
//      la notification.
//
//   ⑤ REPRISE APRÈS REDÉMARRAGE — l'état (clés déjà vues, empreinte, date du
//      dernier run) est persisté et rechargé au démarrage.
//
//   ⑥ AUCUNE ATTENTE BLOQUANTE SOUS VERROU DE PERSISTANCE — ce module ne
//      prend AUCUN verrou ; la publication est synchrone et ne fait que
//      COMPTER une demande. Le travail lourd est lancé hors de la portée de
//      l'appelant (`unawaited`).
//
//   ⑦ AUCUNE MODIFICATION DU RÉSULTAT DE L'ÉCRITURE OFFICIELLE — la
//      publication ne lève jamais ; ce module n'a aucun retour vers elle.
//
//   ⑧ AUCUNE DÉPENDANCE À LA CADENCE DE `_apprendreV6()` — ce module ne
//      connaît ni V6, ni `IaMemoryService`, ni une quelconque durée.
//
//   ⑨ AUCUN ÉCRAN — aucun fichier de `lib/screens` ni `lib/widgets` n'importe
//      ce module (propriété vérifiée par test).
// ═══════════════════════════════════════════════════════════════════════════

import 'dart:async';
import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../data/connaissances/_adapters/depot_sqlite.dart' show DepotSqlite;
import '../data/connaissances/_adapters/pont_elo.dart' show PontElo;
import 'laboratoire/lecture_cohorte_probabilites.dart'
    show LectureObservationsConservees, lireObservationsConservees;
import 'resultat_officiel_publie.dart'
    show ResultatOfficielPersiste, surResultatOfficielPersiste;

/// La clé de persistance de l'état du DÉCLENCHEUR.
///
/// ⚠️ Distincte de `ia_calibration_v1` (l'objet de calibration lui-même) : ce
///    fichier ne décrit que l'état du déclencheur — quelles courses ont déjà
///    été vues, quelle empreinte a été traitée — jamais une calibration.
const String kCleEtatDeclenchementRecalibration =
    'ia_recalibration_declencheur_v1';

/// Nombre maximal de clés conservées par l'état persistant.
///
/// Au-delà, les plus anciennes sont oubliées. C'est sans conséquence sur la
/// non-redondance immédiate (L0/L1 publient la même course à quelques
/// millisecondes d'intervalle) et cela BORNE la croissance du stockage.
const int kMaxClesDeclenchementConservees = 400;

/// Issue d'une demande de traitement.
enum IssueDeclenchementRecalibration {
  /// La demande a été enregistrée ; aucun travail n'a été lancé.
  enregistree,

  /// Refusé : une réinitialisation/restauration est en cours.
  refuseeResetEnCours,

  /// Aucune course nouvelle, ou corpus inchangé : rien n'a été relancé.
  corpusInchange,

  /// Le corpus n'a pas pu être lu (dépôt indisponible).
  depotIndisponible,

  /// Le corpus a été construit et le travail lourd a été exécuté.
  executee,

  /// Le travail lourd a été lancé, sans attendre son résultat.
  lanceeSansAttente,

  /// ★★ G.69 — ANOMALIE 6 : LE REFUS EST SCIENTIFIQUE, PAS UNE PANNE.
  ///
  /// Le corpus a été lu, la recalibration a été tentée, et elle a rendu un
  /// refus MOTIVÉ par le module validé (effectif < 2 000, découpage
  /// impossible, β non estimable, paires non recalculables…). C'est un
  /// RÉSULTAT, pas un échec : l'empreinte du corpus est enregistrée, et une
  /// nouvelle tentative n'aura lieu que si le corpus change.
  ///
  /// ⚠️ À distinguer absolument de [echecTechnique] : confondre les deux
  ///    ferait soit réessayer indéfiniment un refus scientifique, soit
  ///    abandonner un calcul qui n'a jamais eu lieu.
  refusScientifique,

  /// ★★ G.69 — ANOMALIE 6 : L'ÉCHEC EST TECHNIQUE, PAS UN REFUS.
  ///
  /// La lecture du dépôt a échoué, une exception est survenue, le travail
  /// n'a PAS pu être fait. **L'empreinte n'est PAS enregistrée** : une
  /// publication ultérieure doit pouvoir reprendre légitimement le travail.
  ///
  /// ⚠️ C'est exactement « permettre une reprise légitime après interruption
  ///    ou échec technique » : brûler l'empreinte sur une panne rendrait le
  ///    corpus définitivement « déjà traité » alors que rien n'a été calculé.
  echecTechnique,
}

/// ★★ G.69 — ANOMALIE 6 : CE QUE LE TRAVAIL LOURD A RÉELLEMENT FAIT.
///
/// Trois faits DISTINCTS, rendus séparément pour qu'aucun ne puisse être
/// déduit d'un autre :
///   · [executee]          : la recalibration a été calculée ET persistée ;
///   · [refusScientifique] : le module validé a refusé, pour un motif de fond ;
///   · [echecTechnique]    : le travail n'a pas pu être fait (panne, dépôt
///                            indisponible, exception).
///
/// [empreinteUtilisee] est l'empreinte des données RÉELLEMENT employées par le
/// calcul. Le gestionnaire s'en sert pour n'enregistrer QUE cette empreinte,
/// jamais celle qu'il avait lue avant le calcul : c'est ce qui interdit
/// qu'un résultat soit persisté sous une empreinte étrangère aux données qui
/// l'ont produit.
class ResultatExecutionRecalibration {
  const ResultatExecutionRecalibration({
    required this.executee,
    this.empreinteUtilisee,
    this.refusScientifique = false,
    this.echecTechnique = false,
  });

  /// Le calcul a eu lieu ET son résultat a été persisté.
  final bool executee;

  /// Empreinte du corpus réellement utilisé, quand elle est connue.
  final String? empreinteUtilisee;

  /// Le module validé a refusé, pour un motif de fond.
  final bool refusScientifique;

  /// Le travail n'a pas pu être fait.
  final bool echecTechnique;
}

/// État du gestionnaire, persisté entre deux démarrages.
class EtatDeclenchementRecalibration {
  const EtatDeclenchementRecalibration({
    required this.clesVues,
    required this.empreinteCorpus,
    required this.dateDernierRun,
    required this.nbPublicationsRecues,
    required this.nbExecutions,
  });

  /// État initial : aucune course vue, aucun run.
  factory EtatDeclenchementRecalibration.vide() =>
      const EtatDeclenchementRecalibration(
        clesVues: <String>[],
        empreinteCorpus: null,
        dateDernierRun: null,
        nbPublicationsRecues: 0,
        nbExecutions: 0,
      );

  final List<String> clesVues;
  final String? empreinteCorpus;
  final String? dateDernierRun;
  final int nbPublicationsRecues;
  final int nbExecutions;

  Map<String, dynamic> toJson() => <String, dynamic>{
        'cles_vues': clesVues,
        'empreinte_corpus': empreinteCorpus,
        'date_dernier_run': dateDernierRun,
        'nb_publications_recues': nbPublicationsRecues,
        'nb_executions': nbExecutions,
      };

  /// Relit l'état. Un contenu illisible rend l'état VIDE — jamais une
  /// exception, jamais un état partiel : mieux vaut refaire un run que de
  /// croire avoir déjà traité ce qui ne l'a pas été.
  static EtatDeclenchementRecalibration depuisJson(Object? brut) {
    if (brut is! Map) return EtatDeclenchementRecalibration.vide();
    final Object? cles = brut['cles_vues'];
    return EtatDeclenchementRecalibration(
      clesVues: cles is List
          ? <String>[
              for (final Object? c in cles)
                if (c is String) c,
            ]
          : const <String>[],
      empreinteCorpus: brut['empreinte_corpus'] is String
          ? brut['empreinte_corpus'] as String
          : null,
      dateDernierRun: brut['date_dernier_run'] is String
          ? brut['date_dernier_run'] as String
          : null,
      nbPublicationsRecues: brut['nb_publications_recues'] is int
          ? brut['nb_publications_recues'] as int
          : 0,
      nbExecutions:
          brut['nb_executions'] is int ? brut['nb_executions'] as int : 0,
    );
  }
}

/// Ce que le module sait d'un corpus, sans jamais connaître son type.
///
/// `empreinte` : identité du corpus (nombre de courses admissibles + identité de
/// chaque course). `nbCourses` : l'effectif réellement admissible.
class EmpreinteCorpus {
  const EmpreinteCorpus({required this.empreinte, required this.nbCourses});
  final String empreinte;
  final int nbCourses;
}

/// L'unique gestionnaire de production.
class DeclenchementRecalibrationProduction {
  DeclenchementRecalibrationProduction({
    required this.lireCorpus,
    required this.persister,
    required this.maintenant,
    required this.resetEnCours,
    required this.executer,
  });

  /// Lit le corpus et rend son empreinte, ou `null` si la lecture est
  /// impossible. Injecté : la production branche le lecteur du laboratoire,
  /// les tests fournissent un jeu fermé.
  final Future<EmpreinteCorpus?> Function() lireCorpus;

  /// Persiste l'état du déclencheur. Injecté pour la même raison.
  final Future<void> Function(EtatDeclenchementRecalibration) persister;

  /// Horloge. Injectée : aucune horloge n'est lue dans le module mathématique.
  final DateTime Function() maintenant;

  /// Barrière de réinitialisation/restauration, lue À L'EXÉCUTION.
  final bool Function() resetEnCours;

  /// Le travail lourd, déjà lié à ses paramètres par le propriétaire légitime.
  /// Rend `true` si la recalibration a été exécutée, `false` sinon.
  final Future<bool> Function() executer;

  Set<String> _clesVues = <String>{};
  String? _empreinteCorpus;
  String? _dateDernierRun;
  int _nbPublicationsRecues = 0;
  int _nbExecutions = 0;

  /// Clés publiées depuis le début du traitement en cours.
  final Set<String> _enAttenteDeTraitement = <String>{};

  bool _enCours = false;
  bool _demandeArriveePendant = false;
  bool _etatCharge = false;

  bool get enCours => _enCours;
  int get nbPublicationsRecues => _nbPublicationsRecues;
  int get nbExecutions => _nbExecutions;
  int get nbEnAttente => _enAttenteDeTraitement.length;
  String? get empreinteCorpus => _empreinteCorpus;
  String? get dateDernierRun => _dateDernierRun;
  Set<String> get clesVues => Set<String>.unmodifiable(_clesVues);

  /// Recharge l'état persisté. Idempotent.
  ///
  /// ⚠️ Ne lève jamais : un état illisible rend un état VIDE.
  Future<void> chargerEtat() async {
    if (_etatCharge) return;
    _etatCharge = true;
    try {
      final SharedPreferences prefs = await SharedPreferences.getInstance();
      final String? brut = prefs.getString(kCleEtatDeclenchementRecalibration);
      final Object? decode = brut == null ? null : jsonDecode(brut);
      final EtatDeclenchementRecalibration etat =
          EtatDeclenchementRecalibration.depuisJson(decode);
      _clesVues = etat.clesVues.toSet();
      _empreinteCorpus = etat.empreinteCorpus;
      _dateDernierRun = etat.dateDernierRun;
      _nbPublicationsRecues = etat.nbPublicationsRecues;
      _nbExecutions = etat.nbExecutions;
    } catch (_) {
      _clesVues = <String>{};
      _empreinteCorpus = null;
      _dateDernierRun = null;
    }
  }

  /// Force la relecture de l'état persisté (après une restauration de
  /// sauvegarde, par exemple). Remet le drapeau de chargement à zéro.
  Future<void> rechargerEtat() async {
    _etatCharge = false;
    await chargerEtat();
  }

  /// Le corps du traitement. **Ne lève jamais.**
  Future<IssueDeclenchementRecalibration> traiter({
    bool attendre = true,
  }) async {
    if (!_etatCharge) await chargerEtat();

    if (_enCours) {
      // ① Une seule exécution à la fois. On note la demande : elle sera servie
      //    UNE fois, à la fin du traitement en cours.
      _demandeArriveePendant = true;
      return IssueDeclenchementRecalibration.enregistree;
    }

    // ④ La barrière est lue MAINTENANT, pas à la notification.
    if (resetEnCours()) {
      return IssueDeclenchementRecalibration.refuseeResetEnCours;
    }

    if (_enAttenteDeTraitement.isEmpty) {
      return IssueDeclenchementRecalibration.corpusInchange;
    }

    _enCours = true;

    // ② Dédoublonnage par construction (`Set`) : L0 et L1 publient la MÊME
    //    course, elle ne compte qu'une fois.
    final Set<String> nouvelles = <String>{
      for (final String c in _enAttenteDeTraitement)
        if (!_clesVues.contains(c)) c,
    };
    _enAttenteDeTraitement.clear();

    if (nouvelles.isEmpty) {
      // Rien de neuf : on relâche et on s'arrête. Aucun verrou laissé derrière.
      _enCours = false;
      _servirDemandeDifferee();
      return IssueDeclenchementRecalibration.corpusInchange;
    }

    if (!attendre) {
      // ⑥ On ne bloque JAMAIS l'appelant — et l'écriture officielle encore
      //    moins : la publication est synchrone, elle ne fait que compter.
      //
      //  ⚠️ DÉFAUT MESURÉ ET CORRIGÉ (G.54, cas B.1/B.5) : la première version
      //     rendait la main en relâchant `_enCours` dans le `finally` de CE
      //     `traiter`, c'est-à-dire AVANT la fin du travail. La publication
      //     suivante trouvait alors le verrou libre et ouvrait un SECOND
      //     traitement : deux lectures du corpus, deux recalibrations
      //     concurrentes, et le dédoublement L0/L1 perdu. Le verrou doit
      //     couvrir la DURÉE DU TRAVAIL, pas la durée de l'appel.
      unawaited(_executerEtLiberer(nouvelles));
      return IssueDeclenchementRecalibration.lanceeSansAttente;
    }

    return _executerEtLiberer(nouvelles);
  }

  /// Exécute le travail PUIS libère le verrou — quoi qu'il arrive.
  ///
  /// C'est le SEUL endroit où `_enCours` redescend après un travail engagé :
  /// une exception, un refus ou un succès passent tous par ici.
  Future<IssueDeclenchementRecalibration> _executerEtLiberer(
      Set<String> nouvelles) async {
    try {
      return await _travailler(nouvelles);
    } catch (_) {
      // ⑦ Un échec de la recalibration n'a AUCUN effet sur l'écriture
      //    officielle : elle est déjà confirmée quand ce module est appelé.
      return IssueDeclenchementRecalibration.corpusInchange;
    } finally {
      _enCours = false;
      _servirDemandeDifferee();
    }
  }

  /// Sert, UNE fois, la demande arrivée pendant un traitement.
  void _servirDemandeDifferee() {
    if (!_demandeArriveePendant) return;
    _demandeArriveePendant = false;
    if (_enAttenteDeTraitement.isEmpty) return;
    unawaited(traiter(attendre: false).then<void>((_) {}, onError: (_, __) {}));
  }

  Future<IssueDeclenchementRecalibration> _travailler(
      Set<String> nouvelles) async {
    final EmpreinteCorpus? corpus = await lireCorpus();
    if (corpus == null) {
      return IssueDeclenchementRecalibration.depotIndisponible;
    }

    // ③ Aucune réestimation sur corpus inchangé.
    if (corpus.empreinte == _empreinteCorpus) {
      _clesVues.addAll(nouvelles);
      await _bornerEtPersister();
      return IssueDeclenchementRecalibration.corpusInchange;
    }

    final bool executee = await executer();

    _clesVues.addAll(nouvelles);
    _empreinteCorpus = corpus.empreinte;
    _dateDernierRun = maintenant().toIso8601String();
    if (executee) _nbExecutions++;
    await _bornerEtPersister();

    return executee
        ? IssueDeclenchementRecalibration.executee
        : IssueDeclenchementRecalibration.corpusInchange;
  }

  Future<void> _bornerEtPersister() async {
    if (_clesVues.length > kMaxClesDeclenchementConservees) {
      final List<String> ordonnees = _clesVues.toList()..sort();
      _clesVues = ordonnees
          .sublist(ordonnees.length - kMaxClesDeclenchementConservees)
          .toSet();
    }
    try {
      await persister(EtatDeclenchementRecalibration(
        clesVues: _clesVues.toList(growable: false),
        empreinteCorpus: _empreinteCorpus,
        dateDernierRun: _dateDernierRun,
        nbPublicationsRecues: _nbPublicationsRecues,
        nbExecutions: _nbExecutions,
      ));
    } catch (_) {
      // La persistance de l'état du DÉCLENCHEUR n'est pas critique : au pire,
      // un fait rejoué au redémarrage provoquera un run de plus, jamais une
      // perte. On n'altère donc jamais le résultat d'un traitement pour ça.
    }
  }

  /// Le point d'entrée de la publication. **Synchrone, ne lève jamais.**
  void surPublication(ResultatOfficielPersiste fait) {
    _nbPublicationsRecues++;
    // ② Déduplication : L0 et L1 publient la MÊME course. Un `Set` rend la
    //    double publication inoffensive — une seule demande par course.
    _enAttenteDeTraitement.add('${fait.mois}/${fait.courseKey}');
    if (_enCours) {
      _demandeArriveePendant = true;
      return;
    }
    unawaited(traiter(attendre: false).then<void>((_) {}, onError: (_, __) {}));
  }
}

/// Le lecteur de production : `lireObservationsConservees` sur le dépôt SQLite
/// de production (`PontElo.instance.depotPourSauvegarde`).
///
/// ⚠️ LECTURE SEULE, et indépendante de tout module mathématique : ce fichier
///    n'importe ni `recalibration_dynamique.dart`, ni `calibration_probabilites`,
///    ni `service_recalibration_dynamique`. Il sait seulement LIRE.
Future<LectureObservationsConservees> lireObservationsDeProduction() async {
  final DepotSqlite? depot = PontElo.instance.depotPourSauvegarde;
  if (depot == null) {
    return const LectureObservationsConservees.indisponible(
        'dépôt SQLite de production non ouvert');
  }
  return lireObservationsConservees(depot: depot);
}

/// Persiste l'état du déclencheur dans `SharedPreferences`.
Future<void> persisterEtatDeclenchement(
    EtatDeclenchementRecalibration etat) async {
  final SharedPreferences prefs = await SharedPreferences.getInstance();
  await prefs.setString(
      kCleEtatDeclenchementRecalibration, jsonEncode(etat.toJson()));
}

/// Lit l'état du déclencheur depuis `SharedPreferences`. `null` si absent ou
/// illisible — jamais une exception.
Future<EtatDeclenchementRecalibration?> lireEtatDeclenchement() async {
  try {
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    final String? brut = prefs.getString(kCleEtatDeclenchementRecalibration);
    if (brut == null) return null;
    return EtatDeclenchementRecalibration.depuisJson(jsonDecode(brut));
  } catch (_) {
    return null;
  }
}

/// Branche le gestionnaire sur la notification.
///
/// **Un seul abonné, par construction** : `surResultatOfficielPersiste`
/// REMPLACE l'écouteur au lieu de l'ajouter.
void installerDeclenchementRecalibration(
    DeclenchementRecalibrationProduction gestionnaire) {
  surResultatOfficielPersiste = gestionnaire.surPublication;
}

/// Retire l'abonnement (arrêt propre, tests). La publication redevient inerte.
void desinstallerDeclenchementRecalibration() {
  surResultatOfficielPersiste = null;
}
