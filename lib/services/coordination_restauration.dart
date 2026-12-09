// ═══════════════════════════════════════════════════════════════════════════
//  CHANTIER 56 / LOT 1 — ARB-29 §4, puis ★ ARB-40 — SUSPENSION À CHAUD
//  COORDINATION NON DESTRUCTIVE DES OPERATIONS SUR LA MEMOIRE PARTAGEE
//
//  POURQUOI CE FICHIER EXISTE
//
//    ARB-29 §4 est explicite : « Un verrou utilisé uniquement par le
//    coordinateur, mais ignoré par les autres producteurs et consommateurs, ne
//    suffit pas. » Il faut donc un mécanisme que les PRODUCTEURS respectent
//    réellement — pas un drapeau privé.
//
//  ★ ARB-40 — DEUX ÉTATS DISTINCTS, ET C'EST LA CORRECTION DÉCISIVE
//
//    DÉFAUT MESURÉ AVANT ARB-40 :
//      `suspendre()` n'avait AUCUN appelant de production (mesuré : deux
//      occurrences dans `lib/`, toutes deux des commentaires). Donc `_suspendu`
//      valait TOUJOURS `false`, donc `demanderAutorisationEcriture()` répondait
//      TOUJOURS `true`, donc AUCUN producteur n'a jamais été refusé. Le
//      mécanisme existait, était testé, et ne protégeait rien en production.
//      Seconde mesure, tout aussi décisive : `reparer()` était appelé dans un
//      `finally`, donc la période se refermait TOUJOURS — y compris après un
//      échec grave. Aucune protection ne pouvait donc survivre à une
//      restauration ratée.
//
//    CE QUI EXISTE MAINTENANT, ET LA DIFFÉRENCE ENTRE LES DEUX ÉTATS :
//
//      1. LA PÉRIODE CRITIQUE (`suspendre` / `reparer`, état `suspendu`) est
//         TEMPORAIRE. Elle couvre la durée d'une opération de restauration —
//         capture de l'état de récupération, application, contrôles, retour
//         arrière, resynchronisation RAM, validation. Elle est refermée dès que
//         l'opération rend la main, QUE LE VERDICT SOIT BON OU MAUVAIS : c'est
//         une ressource technique, pas une autorisation de reprise.
//
//      2. LA SUSPENSION DURABLE (`suspendreDurablement`, état
//         `suspenduDurablement`) est PERSISTANTE EN MÉMOIRE. Elle n'est posée
//         que dans les situations où l'intégrité des données persistantes ou
//         des mémoires RAM ne peut PLUS être garantie (ARB-40 §1, catégorie D) :
//         retour arrière échoué, ou resynchronisation partielle. Elle survit à
//         la fermeture de la période critique, et elle n'est levée QUE par le
//         responsable de la récupération, après validation (ARB-40 §3).
//
//    ⚠️ CONSÉQUENCE, ET C'EST LE POINT : refermer la période ne rend JAMAIS le
//       fonctionnement normal. `reparer()` est appelé dans un `finally`, mais
//       il ne touche QUE `_suspendu`. Rien, dans ce fichier, ne lève la
//       suspension durable à la place du responsable.
//
//  CE QUE CE MÉCANISME GARANTIT — ET CE QU'IL NE GARANTIT PAS
//
//    ✅ Il empêche un PRODUCTEUR de commencer une écriture pendant la période
//       critique OU pendant une suspension durable.
//    ✅ Il empêche le COORDINATEUR de démarrer une resynchronisation pendant
//       qu'une écriture est en cours : [suspendre] attend que le nombre
//       d'écritures en vol retombe à zéro.
//    ✅ Il est NON DESTRUCTIF : il ne supprime aucune donnée, ne réinitialise
//       aucun acquis, n'écrit rien sur le disque.
//    ✅ Il rend la main après un délai borné plutôt que de bloquer
//       indéfiniment — un interblocage serait pire que le défaut corrigé.
//
//    ❌ Il NE COUVRE PAS les écritures des services protégés eux-mêmes.
//       `IaBadgesService._sauvegarder()` et `IaUserPrefsService._sauvegarder()`
//       ne consultent pas ce mécanisme. Les y brancher exigerait de modifier
//       ces services — INTERDIT par ARB-29 §5, qui impose une demande ciblée
//       préalable selon ARB-28 §7. C'est un ÉCART DÉCLARÉ, pas une garantie
//       silencieusement absente.
//
//  ⚠️ CONSÉQUENCE PRATIQUE DE CET ÉCART : entre le début d'une restauration et
//     la fin de la resynchronisation, une écriture DIRECTE d'un service (par
//     exemple `debloquer()` appelé par l'écran de performance) n'est pas
//     bloquée par ce fichier. La protection réelle contre l'écrasement de
//     données restaurées par un ancien état RAM est assurée EN AVAL, par la
//     resynchronisation elle-même : elle s'exécute après la restauration et
//     remplace les mémoires par l'état du stockage. Le mécanisme ci-dessous
//     couvre les producteurs qui passent par lui, et rien de plus.
// ═══════════════════════════════════════════════════════════════════════════

import 'dart:async';

import 'package:flutter/foundation.dart';
import 'source_projections.dart';

/// Jeton rendu par [CoordinationRestauration.suspendre].
///
/// ⚠️ Il n'est PAS un verrou réentrant : un même appelant qui demanderait deux
/// suspensions verrait la seconde échouer, ce qui est le comportement voulu
/// (deux restaurations simultanées sont précisément ce qu'il faut empêcher).
class JetonSuspension {
  JetonSuspension._(this._coordination, this._generation);

  final CoordinationRestauration _coordination;

  /// ★ ARB-40 §5 — NUMÉRO DE LA PÉRIODE CRITIQUE QUI A DÉLIVRÉ CE JETON.
  ///
  /// ⚠️ SANS LUI, `estActif` ÉTAIT FAUX APRÈS EXPIRATION, ET C'EST MESURÉ :
  ///    la version précédente répondait `_coordination._suspendu`. Un jeton
  ///    d'une période REFERMÉE (`reparer()` déjà appelé) redevenait donc
  ///    « actif » dès qu'une NOUVELLE période s'ouvrait — il suffisait qu'une
  ///    autre restauration démarre entre-temps. Le jeton périmé rouvrait alors
  ///    la porte `executerOperationInterne` au nom d'une période à laquelle il
  ///    n'appartenait pas.
  final int _generation;

  /// Vrai tant que la période critique qui a délivré ce jeton est celle qui est
  /// RÉELLEMENT ouverte.
  ///
  /// Un jeton ne vaut donc que pour SA période : ni avant (`_suspendu` faux),
  /// ni après (génération différente), il ne peut servir.
  bool get estActif =>
      _coordination._suspendu && _coordination._generationPeriode == _generation;

  /// Vrai si ce jeton désigne encore la période critique courante.
  ///
  /// Distinct de [estActif] volontairement : un jeton est « courant » même
  /// quand aucune période n'est ouverte, ce qui permet de distinguer
  /// « jeton périmé » de « jeton valide mais période fermée » dans les
  /// diagnostics et les preuves.
  bool get estDeLaPeriodeCourante =>
      _coordination._generationPeriode == _generation;

  @override
  String toString() => 'JetonSuspension(génération=$_generation, '
      'courante=${_coordination._generationPeriode}, actif=$estActif)';
}

/// État consultable de la coordination.
enum EtatCoordination {
  /// Personne ne détient la période critique et aucune écriture n'est en vol.
  disponible,

  /// Une opération de restauration / resynchronisation est en cours.
  suspendu,

  /// ★ ARB-40 — L'INTÉGRITÉ N'EST PLUS GARANTIE : la suspension est MAINTENUE
  /// au-delà de la période critique, jusqu'à validation par récupération.
  suspenduDurablement,

  /// La période critique n'a pas pu être obtenue dans le délai imparti.
  indisponible,
}

/// ★ ARB-34 — PORTEUR D'UNE AUTORISATION D'ÉCRITURE, PROPAGÉ PAR ZONE.
///
/// POURQUOI UNE ZONE, ET PAS UN COMPTEUR GLOBAL NI UN JETON PASSÉ À LA MAIN :
///
///   · Un compteur global ne permettrait pas de distinguer un appel IMBRIQUÉ
///     d'une opération CONCURRENTE. Autoriser sur simple compteur > 0 ouvrirait
///     une exemption exploitable par n'importe quel producteur ordinaire.
///   · Un jeton passé en paramètre aurait exigé de changer la signature de
///     huit méthodes publiques — donc de modifier leur contrat d'appel.
///   · La zone asynchrone est le seul mécanisme qui réponde exactement à la
///     question posée : « cet appel a-t-il été fait PAR l'opération déjà
///     autorisée ? ». Un appel concurrent, même simultané, s'exécute dans une
///     AUTRE zone et ne voit donc pas ce porteur.
class PorteurEcriture {
  PorteurEcriture({required this.operation});

  /// Nom lisible de l'opération qui a pris l'autorisation.
  final String operation;

  /// Profondeur d'imbrication, pour la traçabilité des tests.
  int profondeur = 1;

  /// Passe à `false` dès que l'autorisation est rendue. Un porteur inactif ne
  /// vaut plus rien, même s'il traîne encore dans une zone.
  bool actif = true;

  @override
  String toString() =>
      'PorteurEcriture($operation, profondeur=$profondeur, actif=$actif)';
}

/// Clé de zone portant le [PorteurEcriture] courant.
final Object _symbolePorteur = Object();

/// ★ ARB-40 §5 / T13 — CLÉ DE ZONE PORTANT LE [JetonSuspension] DE LA PÉRIODE
///   CRITIQUE COURANTE.
///
/// ══ LE DÉFAUT MESURÉ QUE CE PORTEUR CORRIGE ═══════════════════════════════
///
///   `[MESURÉ]` T13 **passe** sur `1e9343c` (immédiatement avant `9b409bd`,
///   fichier complet : `+17: All tests passed!`, EXIT=0) et **échoue** sur
///   `d958533` (isolé ET fichier complet : `Expected: <2>  Actual: <0>`,
///   EXIT=1). Ce n'est donc PAS un échec préexistant : c'est une RÉGRESSION
///   D'ARB-40. Trace obtenue sur l'arbre courant, T13 seul :
///
///     [QuasiGros] importerDepuisBackup REPORTÉ : restauration en cours sans
///                 jeton valide — aucune mutation
///     [PronosticRepo] restaurerDepuisBackup REPORTÉ : restauration en cours
///                 sans jeton valide — aucune mutation
///     Expected: <2>   Actual: <0>
///
///   La cause est mécanique : `restaurerDepuisContenu` ouvre la période
///   critique, puis `_restaurerDepuisJson` appelle les restaurations internes
///   (`QGP.importerDepuisBackup`, `Repo.restaurerDepuisBackup`) qui empruntent
///   la porte `executerOperationInterne` — laquelle exige un `jeton` VALIDE.
///   Aucun jeton n'était transmis : sous période critique, l'écriture était
///   REFUSÉE et la mutation n'avait pas lieu.
///
///   ⚠️ POURQUOI LE DÉFAUT ÉTAIT SILENCIEUX, ET C'EST LE PIRE : refusée, la
///      mutation laissait le stockage dans son état antérieur (vidé juste
///      avant par le test) ; la resynchronisation RAM qui suit RELIT alors ce
///      stockage et le trouve VIDE. Disque et mémoire s'accordent, le bilan
///      est déclaré « réussi », et les deux résultats sont perdus sans qu'un
///      seul contrôle ne signale d'incohérence. C'est exactement le faux
///      succès qu'ARB-40 §1/§5 doit rendre impossible.
///
/// ══ POURQUOI UNE ZONE, ET PAS UN PARAMÈTRE ════════════════════════════════
///
///   · `_restaurerDepuisJson` est atteint par DEUX chemins (JSON historique et
///     conteneur `.ptg` via `Restaurateur`). Faire descendre un jeton en
///     paramètre à travers chacun aurait changé la signature de méthodes
///     privées ET publiques — donc des contrats d'appel — pour une information
///     qui est déjà celle de l'opération en cours.
///   · La zone répond EXACTEMENT à la bonne question : « cet appel appartient-
///     il à l'opération de restauration QUI DÉTIENT la période critique ? »
///     Un producteur concurrent, même simultané, s'exécute dans une AUTRE
///     zone et n'hérite donc pas du jeton.
///   · C'est le mécanisme DÉJÀ EN PLACE depuis ARB-34 pour [PorteurEcriture] :
///     aucune seconde machinerie n'est introduite.
///
///   ⚠️ LA PORTE N'EST PAS ÉLARGIE, ELLE DEVIENT ATTEIGNABLE PAR SON
///      PROPRIÉTAIRE LÉGITIME. Le jeton reste REQUIS : la condition
///      `jeton != null && jeton.estActif && _suspendu` est inchangée. Un
///      `JetonSuspension` ne s'obtient qu'en appelant `suspendre()` — l'acte
///      protégé — et [ouvrirPerimetreDeRestauration] refuse de recouvrir un
///      périmètre déjà ouvert par un AUTRE jeton actif.
final Object _symboleJetonRestauration = Object();

/// ★ ARB-40 §5 (T13, enseignement) — ISSUE OBSERVABLE D'UNE OPÉRATION INTERNE.
///
/// ══ LE DÉFAUT QUE CETTE FILE FERME ═══════════════════════════════════════
///
///   `[MESURÉ]` `QGP.importerDepuisBackup` et `Repo.restaurerDepuisBackup`
///   rendaient `Future<void>` et terminaient toutes deux par un
///   `catch (e) { debugPrint(...) }`. Un appel REFUSÉ par la porte
///   `executerOperationInterne` — et donc une mutation qui N'A PAS EU LIEU —
///   était donc rigoureusement INDISCERNABLE, pour l'appelant, d'une mutation
///   réussie. `_restaurerDepuisJson` enchaînait ensuite sur
///   `succes: true`, sans jamais consulter ces deux résultats.
///
///   C'est exactement le faux succès de T13, et la correction du jeton ne
///   suffisait pas à le rendre impossible : elle supprimait UNE cause de refus,
///   elle ne rendait pas les autres observables.
///
/// ══ CE QUE CETTE FILE EST, ET CE QU'ELLE N'EST PAS ═══════════════════════
///
///   · Ce n'est PAS un mécanisme de sécurité : elle ne décide rien, n'ouvre
///     aucune porte, ne bloque aucune écriture. La porte et ses conditions
///     sont INCHANGÉES.
///   · C'est un RÉSULTAT : il rapporte ce qui s'est réellement passé, pour que
///     l'appelant puisse EN TENIR COMPTE avant d'annoncer un succès.
enum IssueOperationInterne {
  /// La mutation a été exécutée et a rendu la main sans lever.
  appliquee,

  /// La porte a refusé l'opération : AUCUNE mutation n'a eu lieu.
  ///
  /// ⚠️ Ce n'est pas une erreur de l'opération, c'est un REFUS DE LA PORTE.
  ///    Le distinguer d'[echouee] est indispensable : les deux laissent des
  ///    états différents derrière eux.
  refusee,

  /// La mutation a été tentée et a LEVÉ : son effet est INDÉTERMINÉ.
  ///
  /// ⚠️ On ne peut pas affirmer que rien n'a été écrit : la levée peut
  ///    survenir après une écriture partielle. C'est pourquoi ce cas ne doit
  ///    jamais être présenté comme un simple refus.
  echouee,
}

/// Résultat d'une opération interne de restauration.
///
/// ══ ⚠️ CE QUE [appliquee] NE SIGNIFIE **PAS** ═══════════════════════════════
///
///   La première version de cette file se contentait d'observer « la porte a
///   laissé passer et l'action n'a pas levé ». C'ÉTAIT INSUFFISANT, ET C'EST
///   DÉMONTRABLE : `QGP._executerImportBackup` et
///   `Repo._executerRestaurationDepuisBackup` enveloppent TOUT leur corps dans
///   un `try/catch` qui avale l'exception (`debugPrint`). Une exception
///   réellement survenue à l'intérieur — donc une application PARTIELLE —
///   remontait donc comme « aucune exception », et le résultat aurait été
///   `appliquee` : exactement le faux succès que T13 a mesuré sur un autre
///   chemin.
///
///   C'est pourquoi l'issue est désormais CONFRONTÉE à un [ControleApplication] :
///   le service doit déclarer ce qui a été RÉELLEMENT produit (les objets
///   attendus sont-ils présents ?), pas se contenter de n'avoir rien levé.
///   « Aucune exception remontée » n'est pas « application réussie ».
class ResultatOperationInterne {
  const ResultatOperationInterne(
    this.issue, {
    this.erreur,
    this.ecart,
    this.absorbee = false,
  });

  final IssueOperationInterne issue;

  /// Message d'erreur, renseigné pour [IssueOperationInterne.echouee].
  final String? erreur;

  /// Écart constaté entre l'état attendu et l'état réellement appliqué.
  ///
  /// Non nul lorsque l'action n'a pas levé MAIS que le contrôle d'application
  /// a échoué : c'est la trace d'une exception ABSORBÉE par un `try/catch`
  /// interne, ou d'une application partielle.
  final String? ecart;

  /// Vrai si une exception a été absorbée à l'intérieur de l'action.
  ///
  /// ⚠️ Sert à distinguer les deux faux succès possibles : « rien n'a levé et
  ///    tout est là » (sain) contre « rien n'a levé mais il manque des
  ///    données » (l'exception a été avalée par le `catch` historique).
  final bool absorbee;

  /// Vrai si la mutation a réellement été appliquée **et vérifiée**.
  ///
  /// ⚠️ Ce n'est plus « l'opération s'est bien passée » au sens faible : le
  ///    contrôle d'application a CONFIRMÉ que les données attendues sont
  ///    présentes. Il ne prouve toujours PAS la persistance disque — les deux
  ///    `_sauvegarder()` de ces services avalent leurs erreurs d'écriture.
  bool get appliquee => issue == IssueOperationInterne.appliquee && !absorbee;

  /// Vrai si l'opération n'a PAS produit l'état attendu.
  ///
  /// Un appelant qui annoncerait un succès global en ignorant ce booléen
  /// reproduirait exactement le défaut de T13.
  bool get nonAboutie => !appliquee;

  @override
  String toString() => 'ResultatOperationInterne(${issue.name}'
      '${absorbee ? ", ABSORBÉE" : ""}'
      '${ecart == null ? "" : ", écart: $ecart"}'
      '${erreur == null ? "" : ", erreur: $erreur"})';
}

/// ★ ARB-40 §5 — CONTRÔLE D'APPLICATION D'UNE OPÉRATION INTERNE.
///
/// Le service DÉCLARE ce qu'il vient de produire ; il ne juge pas lui-même de
/// la réussite. Rendre `null` signifie « conforme à ce qui était attendu » ;
/// rendre une chaîne décrit l'écart constaté.
///
/// ⚠️ POURQUOI CE N'EST PAS UNE SIMPLE CARDINALITÉ : compter les éléments ne
///    prouve pas que CE SONT LES BONS. Le contrôle porte donc sur l'identité
///    des objets attendus (voir `_attendu`, construit depuis la charge
///    restaurée), pas sur un total.
///
/// ⚠️ POURQUOI IL EST ASYNCHRONE (mesuré, pas supposé) :
///
///    Un contrôle qui ne regarde que la RAM ne peut pas distinguer
///    « appliqué ET persisté » de « appliqué en RAM mais écriture disque
///    ÉCHOUÉE ». Or les deux `_sauvegarder()` concernés enveloppent leur
///    écriture dans un `catch { debugPrint }` : un échec de persistance y est
///    INOBSERVABLE de l'extérieur.
///
///    Constater la persistance exige une RELECTURE du stockage, donc une
///    frontière asynchrone. Le type était synchrone ; il ne pouvait pas
///    exprimer cette vérification. Le rendre asynchrone ne change RIEN à la
///    porte ni à l'autorisation : seule la capacité de CONTRÔLE est étendue.
///
/// ⚠️ CE QU'UN CONTRÔLE ASYNCHRONE NE DOIT PAS FAIRE : lire le cache legacy
///    (`SharedPreferences.getString`) pour prouver une écriture. Mesuré dans
///    `shared_preferences-2.5.3/lib/src/shared_preferences_legacy.dart`
///    l.178-187 : `_setValue` écrit `_preferenceCache[key] = value` AVANT
///    d'appeler `_store.setValue(...)`. Un `getString` juste après rendrait
///    donc la valeur MÊME SI l'écriture réelle avait échoué — ce serait un
///    contrôle qui ne prouve rien. La relecture doit passer par
///    `SharedPreferences.reload()` (l.227-232), qui VIDE le cache puis le
///    remplit depuis le store : c'est le seul canal officiel qui distingue
///    une écriture réussie d'une écriture perdue.
typedef ControleApplication = Future<String?> Function();

/// Coordination des opérations qui touchent la mémoire partagée.
///
/// ⚠️ Aucune écriture disque, aucune suppression, aucune réinitialisation.
class CoordinationRestauration {
  CoordinationRestauration._();

  static final CoordinationRestauration instance = CoordinationRestauration._();

  /// Nombre d'écritures de producteurs actuellement en vol.
  int _ecrituresEnVol = 0;
  int get ecrituresEnVol => _ecrituresEnVol;

  /// ★ ARB-34 — Nombre de refus opposés à un producteur.
  ///
  /// ⚠️ Exposé pour la MESURE, pas pour la décision : c'est ce qui permet de
  /// démontrer qu'une opération a réellement été reportée, au lieu de croire
  /// qu'elle l'a été parce que le code semble le dire.
  int _nbRefus = 0;
  int get nbRefus => _nbRefus;

  /// ★ ARB-40 — Nombre de refus opposés au titre de la SUSPENSION DURABLE.
  ///
  /// Distinct de [nbRefus] pour que la preuve soit lisible : `nbRefus` mesure
  /// la période critique temporaire, celui-ci mesure la protection qui SURVIT
  /// à l'échec. Les confondre rendrait impossible de démontrer lequel des deux
  /// mécanismes a réellement refusé une écriture.
  int _nbRefusDurable = 0;
  int get nbRefusDurable => _nbRefusDurable;

  /// Nombre d'appels imbriqués reconnus comme appartenant à une opération déjà
  /// autorisée. Sert à prouver que la réentrance sert vraiment.
  int _nbImbrications = 0;
  int get nbImbrications => _nbImbrications;

  /// Délai au-delà duquel on rend la main plutôt que de bloquer.
  static const Duration delaiAttenteEcritures = Duration(seconds: 5);

  /// Pas d'échantillonnage pendant l'attente.
  static const Duration pasAttente = Duration(milliseconds: 20);

  bool _suspendu = false;
  String? _motifSuspension;
  String? get motifSuspension => _motifSuspension;

  // ══════════════════════════════════════════════════════════════════════
  //  ★ ARB-40 — SUSPENSION DURABLE, DISTINCTE DE LA PÉRIODE CRITIQUE
  // ══════════════════════════════════════════════════════════════════════
  //
  //  ⚠️ POURQUOI DEUX DRAPEAUX ET PAS UN SEUL :
  //
  //    La période critique est une RESSOURCE TECHNIQUE : elle doit être rendue
  //    quoi qu'il arrive, sinon un blocage du coordinateur empêcherait toute
  //    nouvelle tentative de récupération — exactement l'inverse du but.
  //    La suspension durable est un VERDICT D'INTÉGRITÉ : elle ne doit être
  //    levée que par celui qui a constaté le retour à un état sain.
  //
  //    Les confondre obligerait soit à ne jamais refermer la période (donc à
  //    condamner l'application même sur un fichier simplement invalide), soit
  //    à lever la suspension dans un `finally` (donc à ne rien protéger).
  //    ARB-40 §3 tranche : « Un finally peut libérer les ressources
  //    techniques nécessaires, mais ne doit pas autoriser automatiquement la
  //    reprise du fonctionnement normal. »
  bool _suspenduDurablement = false;
  String? _motifSuspensionDurable;
  DateTime? _dateSuspensionDurable;

  /// Vrai si une incohérence non résolue interdit le fonctionnement normal.
  bool get suspenduDurablement => _suspenduDurablement;

  /// ★ ARB-40 §4 — SIGNAL D'ÉTAT, LISIBLE PAR L'INTERFACE.
  ///
  /// POURQUOI CE SIGNAL EXISTE : refuser les écritures de producteurs ne suffit
  /// pas. Tant que l'écran normal reste affiché, l'utilisateur peut lire et
  /// interpréter des données dont l'intégrité n'est plus garantie — « la
  /// suspension doit empêcher le fonctionnement normal, pas seulement certaines
  /// écritures ». L'interface a donc besoin d'un moyen de CONNAÎTRE l'état sans
  /// interroger un service applicatif (qui, précisément, n'est pas fiable).
  ///
  /// ⚠️ CE N'EST QU'UN MIROIR DE [suspenduDurablement]. Il ne décide rien, ne
  ///    lève rien, n'écrit rien. Il est mis à jour dans les deux seules méthodes
  ///    autorisées à changer l'état durable — c'est ce qui garantit qu'il ne
  ///    peut pas annoncer autre chose que la réalité.
  final ValueNotifier<bool> suspensionDurable = ValueNotifier<bool>(false);

  /// Motif de la suspension durable, `null` si aucune.
  String? get motifSuspensionDurable => _motifSuspensionDurable;

  /// ★ ARB-40 §5 — NUMÉRO DE LA PÉRIODE CRITIQUE COURANTE.
  ///
  /// Incrémenté à CHAQUE ouverture réussie de période (`suspendre()`), jamais
  /// ailleurs. Il sert uniquement à faire expirer les jetons : un
  /// [JetonSuspension] ne vaut que pour la génération qui l'a délivré.
  ///
  /// ⚠️ CE N'EST PAS UN COMPTEUR DE SÉCURITÉ AJOUTÉ À CÔTÉ DES AUTRES : c'est
  ///    l'identité de la période, sans laquelle `estActif` ne pouvait pas
  ///    distinguer « ma période est ouverte » de « une période est ouverte ».
  int _generationPeriode = 0;
  int get generationPeriode => _generationPeriode;

  /// Date de pose de la suspension durable, pour le journal et l'interface.
  DateTime? get dateSuspensionDurable => _dateSuspensionDurable;

  /// Vrai si une écriture de producteur doit être REFUSÉE à cet instant.
  ///
  /// Les deux causes sont volontairement réunies ici : un producteur n'a pas
  /// à connaître la différence entre « restauration en cours » et « état
  /// incohérent non résolu ». Dans les deux cas, écrire n'est pas permis.
  bool get ecritureRefusee => _suspendu || _suspenduDurablement;

  EtatCoordination get etat {
    if (_suspenduDurablement) return EtatCoordination.suspenduDurablement;
    if (_suspendu) return EtatCoordination.suspendu;
    return EtatCoordination.disponible;
  }

  /// Demande l'autorisation d'écrire. Répond `false` pendant une période
  /// critique.
  ///
  /// ⚠️ Un producteur qui reçoit `false` doit RENONCER à écrire et le
  /// signaler. Ne pas écrire est réversible ; écrire par-dessus un état
  /// restauré ne l'est pas.
  ///
  /// ★ ARB-34 — CETTE API EST COMPATIBLE AVEC LA RÉENTRANCE.
  ///   Si l'appel a lieu DANS le contexte d'une opération déjà autorisée (zone
  ///   courante porteuse d'un [PorteurEcriture] actif), l'autorisation est
  ///   accordée SANS incrémenter le compteur d'écritures en vol. Sans cela, un
  ///   appel imbriqué légitime ferait attendre `suspendre()` sur lui-même.
  bool demanderAutorisationEcriture() {
    final porteur = Zone.current[_symbolePorteur];
    if (porteur is PorteurEcriture && porteur.actif) {
      porteur.profondeur++;
      _nbImbrications++;
      return true;
    }
    // ★ ARB-40 — LA SUSPENSION DURABLE REFUSE APRÈS LA FERMETURE DE LA PÉRIODE.
    //   Sans cette seconde condition, la protection disparaîtrait dès que
    //   `reparer()` a rendu la période critique, c'est-à-dire au pire moment.
    if (_suspenduDurablement) {
      _nbRefusDurable++;
      if (kDebugMode) {
        debugPrint('[Coordination] écriture refusée : SUSPENSION DURABLE '
            '(${_motifSuspensionDurable ?? "sans motif"})');
      }
      return false;
    }
    if (_suspendu) {
      _nbRefus++;
      if (kDebugMode) {
        debugPrint('[Coordination] écriture refusée : période critique en '
            'cours (${_motifSuspension ?? "sans motif"})');
      }
      return false;
    }
    _ecrituresEnVol++;
    return true;
  }

  /// Signale la fin d'une écriture autorisée.
  void terminerEcriture() {
    if (_ecrituresEnVol > 0) _ecrituresEnVol--;
  }
  /// ★ ARB-34 — EXÉCUTION D'UNE ÉCRITURE DE PRODUCTEUR, AVEC RÉENTRANCE.
  ///
  ///   - Si l'appel est IMBRIQUÉ dans une opération déjà autorisée (même zone),
  ///     [action] s'exécute directement : aucun compteur n'est touché, donc
  ///     aucune attente sur soi-même, donc AUCUN INTERBLOCAGE.
  ///   - Sinon, si une période critique est ouverte, [lorsqueRefuse] est
  ///     appelé : le producteur RENONCE avant toute mutation RAM.
  ///   - Sinon, une autorisation est prise AVANT [action] et rendue APRÈS son
  ///     `await`, la zone portant le porteur pour les appels imbriqués.
  ///
  /// ⚠️ C'est ce qui répond à ARB-30 : l'autorisation couvre les mutations RAM
  /// ET l'écriture persistante, pas seulement la dernière instruction.
  Future<T> executerEcriture<T>({
    required String operation,
    required Future<T> Function() action,
    required T Function() lorsqueRefuse,
  }) async {
    final porteurExistant = Zone.current[_symbolePorteur];
    if (porteurExistant is PorteurEcriture && porteurExistant.actif) {
      porteurExistant.profondeur++;
      _nbImbrications++;
      if (kDebugMode) {
        debugPrint('[Coordination] $operation : appel IMBRIQUÉ reconnu '
            '(profondeur ${porteurExistant.profondeur})');
      }
      try {
        return await action();
      } finally {
        porteurExistant.profondeur--;
      }
    }

    if (_suspenduDurablement) {
      _nbRefusDurable++;
      if (kDebugMode) {
        debugPrint('[Coordination] $operation : REPORTÉ — SUSPENSION DURABLE '
            '(${_motifSuspensionDurable ?? "sans motif"})');
      }
      return lorsqueRefuse();
    }

    if (_suspendu) {
      _nbRefus++;
      if (kDebugMode) {
        debugPrint('[Coordination] $operation : REPORTÉ — période critique en '
            'cours (${_motifSuspension ?? "sans motif"})');
      }
      return lorsqueRefuse();
    }

    final porteur = PorteurEcriture(operation: operation);
    _ecrituresEnVol++;
    try {
      // La zone porte le porteur : tout appel imbriqué, synchrone ou
      // asynchrone, le retrouve et n'ouvre pas une seconde autorisation.
      return await runZoned(
        () => action(),
        zoneValues: <Object, Object>{_symbolePorteur: porteur},
      );
    } finally {
      porteur.actif = false;
      if (_ecrituresEnVol > 0) _ecrituresEnVol--;
    }
  }

  /// ★ ARB-34 §3 — EXÉCUTION D'UNE OPÉRATION INTERNE À LA RESTAURATION.
  ///
  /// POURQUOI CETTE SECONDE PORTE EXISTE, ET CE QU'ELLE N'EST PAS :
  ///
  ///   `importerDepuisBackup` et `restaurerDepuisBackup` écrivent dans les
  ///   mêmes services que les producteurs ordinaires, mais ils appartiennent
  ///   à l'opération de restauration elle-même. Les bloquer pendant la
  ///   resynchronisation reviendrait à empêcher la restauration de terminer.
  ///
  ///   ⚠️ CE N'EST PAS UNE EXEMPTION GÉNÉRALE. Les deux conditions suivantes
  ///      sont EXIGÉES, et aucune ne suffit seule :
  ///        1. une période critique est effectivement OUVERTE (donc une
  ///           restauration est réellement en cours, ce qui n'est le cas que
  ///           si un jeton a été obtenu par [suspendre]) ;
  ///        2. l'appel fournit un jeton de suspension VALIDE et ACTIF.
  ///      Un producteur ordinaire n'obtient pas de jeton : il ne peut donc pas
  ///      emprunter cette porte. Il lui faudrait ouvrir lui-même une période
  ///      critique, ce qui est précisément l'acte protégé.
  ///
  ///   ⚠️ SI AUCUNE PÉRIODE N'EST OUVERTE, le comportement est celui d'un
  ///      producteur ordinaire : l'écriture est autorisée normalement. Une
  ///      restauration hors période critique ne doit pas être bloquée par un
  ///      mécanisme qui ne protège rien à cet instant.
  Future<T> executerOperationInterne<T>({
    required String operation,
    required JetonSuspension? jeton,
    required Future<T> Function() action,
    required T Function() lorsqueRefuse,
  }) async {
    final porteurExistant = Zone.current[_symbolePorteur];
    if (porteurExistant is PorteurEcriture && porteurExistant.actif) {
      porteurExistant.profondeur++;
      _nbImbrications++;
      try {
        return await action();
      } finally {
        porteurExistant.profondeur--;
      }
    }

    // ★ ARB-40 §5 / T13 — JETON HÉRITÉ DE LA PÉRIODE CRITIQUE COURANTE.
    //
    //   ⚠️ CE N'EST PAS UNE SECONDE RÈGLE, C'EST LA MÊME RÈGLE ALIMENTÉE.
    //      La condition ci-dessous est INCHANGÉE et reste SEULE juge : le jeton
    //      hérité est simplement substitué au `null` d'un appelant qui n'avait
    //      aucun jeton à transmettre, puis soumis aux mêmes trois tests
    //      (`non nul`, `estActif`, `_suspendu`). Un jeton périmé (période
    //      refermée) ne satisfait PAS `estActif`, un jeton d'une autre
    //      opération non plus : il n'ouvre donc rien.
    //
    //   ⚠️ POURQUOI CETTE SUBSTITUTION EST NÉCESSAIRE, MESURÉE : sans elle,
    //      les restaurations internes du chemin JSON étaient REFUSÉES pendant
    //      la période que leur propre opération venait d'ouvrir (T13 :
    //      `[QuasiGros] … REPORTÉ`, `[PronosticRepo] … REPORTÉ`), et le refus,
    //      silencieux, produisait un faux succès avec perte de données.
    //
    //   ⚠️ POURQUOI ELLE NE PROFITE PAS À UN PRODUCTEUR : le jeton n'est posé
    //      dans la zone que par [ouvrirPerimetreDeRestauration], qui exige un
    //      [JetonSuspension] — donc une période critique effectivement ouverte
    //      par `suspendre()`. Un producteur ordinaire n'en détient aucun.
    final JetonSuspension? jetonEffectif =
        jeton ?? Zone.current[_symboleJetonRestauration] as JetonSuspension?;
    final jetonValide = jetonEffectif != null &&
        jetonEffectif.estActif &&
        _suspendu;

    // ★ ARB-40 §5 — LA SUSPENSION DURABLE N'EST PAS UNE CONDAMNATION.
    //
    //   ⚠️ CE BLOC EST UNE DÉCISION, PAS UNE OMISSION. Sous suspension durable,
    //      une opération interne portant un JETON VALIDE reste AUTORISÉE,
    //      parce que ce jeton ne peut être obtenu qu'en ouvrant la période
    //      critique — c'est-à-dire par le responsable de l'opération ou de la
    //      récupération, et par lui seul. Refuser ce cas rendrait toute
    //      récupération impossible : l'application resterait bloquée à vie,
    //      ce qu'ARB-40 §5 interdit explicitement.
    //
    //   ⚠️ Un PRODUCTEUR ORDINAIRE n'obtient pas de jeton : il est refusé par
    //      la branche `!jetonValide && _suspendu` ci-dessous, puis, période
    //      fermée, par `executerEcriture`. La protection est donc intacte.
    if (!jetonValide && _suspendu) {
      // Une période critique est ouverte MAIS l'appelant n'apporte pas de jeton
      // valide : c'est un producteur ordinaire déguisé. On refuse.
      _nbRefus++;
      if (kDebugMode) {
        debugPrint('[Coordination] $operation : opération interne REFUSÉE — '
            'période critique ouverte sans jeton valide');
      }
      return lorsqueRefuse();
    }

    if (!_suspendu) {
      // Aucune période critique. Mais ★ ARB-40 : une SUSPENSION DURABLE peut
      // être active, et elle doit refuser un producteur ordinaire. Le contrôle
      // est fait ici plutôt que dans `executerEcriture` pour que le refus soit
      // compté au bon endroit et ne parte pas par la mauvaise porte.
      if (_suspenduDurablement) {
        _nbRefusDurable++;
        if (kDebugMode) {
          debugPrint('[Coordination] $operation : opération interne REFUSÉE — '
              'SUSPENSION DURABLE active '
              '(${_motifSuspensionDurable ?? "sans motif"})');
        }
        return lorsqueRefuse();
      }
      // Rien à protéger, on exécute normalement.
      return executerEcriture(
        operation: operation,
        action: action,
        lorsqueRefuse: lorsqueRefuse,
      );
    }

    // Période critique ouverte + jeton valide : opération interne légitime.
    // Aucun compteur n'est incrémenté — la période est déjà critique, et
    // `suspendre()` a déjà attendu les écritures antérieures.
    if (kDebugMode) {
      debugPrint('[Coordination] $operation : opération interne de '
          'restauration autorisée par jeton');
    }
    return action();
  }

  /// ★ ARB-40 §5 / T13 — EXÉCUTE UNE OPÉRATION DE RESTAURATION EN PORTANT SON
  ///   JETON DANS LA ZONE COURANTE.
  ///
  /// POURQUOI CETTE MÉTHODE EXISTE, ET CE QU'ELLE N'EST PAS :
  ///
  ///   `restaurerDepuisContenu` détient légitimement la période critique (il
  ///   l'a obtenue par `suspendre()`). Les restaurations internes qu'il
  ///   déclenche — `QGP.importerDepuisBackup`, `Repo.restaurerDepuisBackup` —
  ///   appartiennent à CETTE opération : elles doivent écrire, sinon la
  ///   restauration ne restaure rien.
  ///
  ///   ⚠️ SANS ELLE, MESURÉ : ces deux méthodes étaient refusées
  ///      (`… REPORTÉ : restauration en cours sans jeton valide`) alors que la
  ///      période avait été ouverte par leur propre appelant. Le refus étant
  ///      silencieux, la resynchronisation RAM relisait ensuite un stockage
  ///      jamais réécrit, disque et mémoire concordaient, et la restauration
  ///      était déclarée réussie en ayant perdu les données (T13).
  ///
  ///   ⚠️ CE N'EST PAS UNE EXEMPTION : elle EXIGE un [JetonSuspension] et
  ///      refuse de recouvrir un périmètre déjà ouvert par un AUTRE jeton
  ///      actif. Elle ne fait que rendre le jeton visible aux appels
  ///      imbriqués, par le mécanisme de zone déjà utilisé depuis ARB-34.
  Future<T> ouvrirPerimetreDeRestauration<T>({
    required JetonSuspension jeton,
    required Future<T> Function() action,
  }) {
    final existant = Zone.current[_symboleJetonRestauration];
    if (existant is JetonSuspension && existant.estActif) {
      // Périmètre déjà ouvert : on ne recouvre pas un jeton par un autre, et
      // on n'en invente pas un second. L'appel est simplement imbriqué.
      if (!identical(existant, jeton)) {
        throw StateError(
          'périmètre de restauration déjà ouvert par une AUTRE période '
          'critique : deux opérations ne peuvent pas partager le même '
          'périmètre d\'écriture.',
        );
      }
      return action();
    }
    return runZoned(
      action,
      zoneValues: <Object, Object>{_symboleJetonRestauration: jeton},
    );
  }

  /// ★ ARB-40 §5 (T13, enseignement) — EXÉCUTE UNE OPÉRATION INTERNE DE
  ///   RESTAURATION ET RAPPORTE CE QUI S'EST RÉELLEMENT PASSÉ.
  ///
  /// ══ POURQUOI CETTE MÉTHODE EXISTE ═══════════════════════════════════════
  ///
  ///   `[MESURÉ]` Les deux opérations internes du chemin JSON rendaient
  ///   `Future<void>` et avalaient leurs erreurs. Un refus de la porte
  ///   produisait donc EXACTEMENT la même observation qu'un succès : rien du
  ///   tout. L'appelant ne pouvait pas — et ne le faisait pas — tenir compte
  ///   du résultat avant d'annoncer `succes: true`.
  ///
  ///   Cette méthode NE CHANGE RIEN À LA DÉCISION D'AUTORISER : elle délègue à
  ///   [executerOperationInterne], avec les mêmes conditions, le même jeton et
  ///   les mêmes refus. Elle se contente de RENDRE l'issue au lieu de la
  ///   perdre.
  ///
  /// ⚠️ LA DISTINCTION `refusee` / `echouee` N'EST PAS DÉCORATIVE :
  ///    · `refusee`  → la porte n'a rien laissé passer, AUCUNE mutation ;
  ///    · `echouee`  → l'action a été TENTÉE puis a levé, l'effet est
  ///                   INDÉTERMINÉ (une écriture partielle est possible).
  ///    Les traiter pareil reviendrait à affirmer « rien n'a changé » dans un
  ///    cas où on ne le sait pas.
  ///
  /// ⚠️ [controle] EST OBLIGATOIRE, ET C'EST LE POINT : les corps de ces
  ///    services sont enveloppés d'un `try/catch` historique qui ABSORBE
  ///    l'exception. Sans confrontation, une exception absorbée produirait
  ///    mécaniquement `appliquee` — le faux succès de T13, par une autre
  ///    porte. Le contrôle est donc la SEULE preuve que les données attendues
  ///    sont réellement là.
  Future<ResultatOperationInterne> executerOperationInterneObservable({
    required String operation,
    required JetonSuspension? jeton,
    required Future<void> Function() action,
    required ControleApplication controle,
  }) async {
    var issue = IssueOperationInterne.refusee;
    try {
      await executerOperationInterne<void>(
        operation: operation,
        jeton: jeton,
        lorsqueRefuse: () {
          // ⚠️ On ne fait RIEN ici : `lorsqueRefuse` est synchrone et rend
          //    `void`. Marquer l'issue suffit — c'est précisément l'information
          //    qui manquait. Aucune mutation n'a lieu, la porte l'a décidé.
          issue = IssueOperationInterne.refusee;
        },
        action: () async {
          // La porte a laissé passer : à partir d'ici, une levée éventuelle
          // vient de l'ACTION, pas du refus.
          issue = IssueOperationInterne.appliquee;
          await action();
        },
      );
    } catch (e) {
      // ⚠️ L'ACTION A ÉTÉ TENTÉE ET A LEVÉ. On ne peut pas affirmer que rien
      //    n'a été écrit : une écriture partielle a pu précéder la levée.
      return ResultatOperationInterne(
        IssueOperationInterne.echouee,
        erreur: e.toString(),
      );
    }

    if (issue == IssueOperationInterne.refusee) {
      // La porte a refusé : aucune mutation, et surtout AUCUN contrôle à faire.
      // Confronter un état attendu à un état jamais appliqué décrirait un écart
      // réel mais trompeur : la cause est le REFUS, pas une application
      // partielle.
      return const ResultatOperationInterne(IssueOperationInterne.refusee);
    }

    // ── ★ LA PORTE A LAISSÉ PASSER ET RIEN N'A REMONTÉ. CE N'EST PAS UNE
    //      PREUVE. On confronte à l'état RÉELLEMENT constaté.
    final ecart = await controle();
    if (ecart != null) {
      // ⚠️ L'action n'a pas levé, mais les données attendues ne sont pas là :
      //    une exception a été ABSORBÉE par le `try/catch` historique du
      //    service. Déclarer `appliquee` ici serait un faux succès.
      if (kDebugMode) {
        debugPrint('[Coordination] $operation : porte franchie SANS erreur '
            'remontée, mais application NON CONFORME — $ecart');
      }
      return ResultatOperationInterne(
        IssueOperationInterne.refusee,
        ecart: ecart,
        absorbee: true,
      );
    }
    return const ResultatOperationInterne(IssueOperationInterne.appliquee);
  }

  /// Ouvre une période critique.
  ///
  /// Attend que les écritures en vol retombent à zéro, puis suspend les
  /// nouvelles autorisations. Rend un jeton, ou lève si le délai est dépassé.
  ///
  /// ⚠️ Pourquoi attendre : une écriture commencée AVANT la restauration mais
  /// terminée APRÈS réécrirait un état ancien rassemblé en mémoire avant le
  /// remplacement du stockage. ARB-29 §4 exige de couvrir « y compris les
  /// opérations déjà en cours au moment de la restauration ».
  Future<JetonSuspension> suspendre({
    required String motif,
    Duration delai = delaiAttenteEcritures,
  }) async {
    if (_suspendu) {
      throw StateError(
        'coordination impossible : une période critique est déjà ouverte '
        '(${_motifSuspension ?? "sans motif"}). Deux restaurations '
        'simultanées ne peuvent pas partager la même mémoire.',
      );
    }

    final chrono = Stopwatch()..start();
    while (_ecrituresEnVol > 0) {
      if (chrono.elapsed >= delai) {
        throw TimeoutException(
          'coordination impossible : $_ecrituresEnVol écriture(s) toujours en '
          'vol après ${delai.inSeconds}s. Refuser est préférable à écraser un '
          'état que ces écritures sont en train de modifier.',
          delai,
        );
      }
      await Future<void>.delayed(pasAttente);
    }

    _suspendu = true;
    _motifSuspension = motif;
    // ★ ARB-40 §5 — NOUVELLE PÉRIODE, NOUVELLE GÉNÉRATION.
    //
    //   Un jeton délivré par une période ANTÉRIEURE — donc déjà refermée —
    //   porte une génération révolue et ne pourra plus jamais satisfaire
    //   `estActif`, même si une période est de nouveau ouverte. C'est ce qui
    //   rend l'expiration RÉELLE au lieu de dépendre d'un simple booléen
    //   partagé.
    _generationPeriode++;
    if (kDebugMode) {
      debugPrint('[Coordination] période critique OUVERTE ($motif, '
          'génération $_generationPeriode)');
    }
    // ★ CHANTIER 56 / LOT 3 / É9 — LA SOURCE COMMUNE EST INVALIDÉE ICI.
    //
    //   Une restauration va REMPLACER l'état de données. Toute projection
    //   gardée en RAM décrit l'état d'AVANT : la réutiliser après la
    //   restauration afficherait un pronostic qui n'existe plus en base.
    //
    //   ⚠️ Même emplacement que les autres invalidations de cache du
    //      mécanisme de restauration, aucune horloge supplémentaire, aucun
    //      second état : les entrées sont simplement oubliées, et la
    //      prochaine demande relira l'état restauré.
    SourceProjections.instance.invaliderTout();
    return JetonSuspension._(this, _generationPeriode);
  }

  /// Ferme la période critique.
  ///
  /// Idempotent : appeler deux fois ne lève pas et ne rouvre rien.
  ///
  /// ★ ARB-40 §5 — CE JETON DOIT ÊTRE CELUI DE LA PÉRIODE COURANTE.
  ///
  ///   ⚠️ DÉFAUT MESURÉ QUE CE CONTRÔLE FERME : la version précédente fermait
  ///      la période ouverte SANS REGARDER LE JETON REÇU. Un appelant qui avait
  ///      conservé un jeton PÉRIMÉ pouvait donc refermer la période d'une AUTRE
  ///      opération — ou la sienne, un instant trop tard — et rendre la main à
  ///      des producteurs alors que la restauration était encore en cours.
  ///      C'est exactement « aucune opération différée incompatible ne doit
  ///      bénéficier indûment de cette autorisation ».
  ///
  ///   ⚠️ UN JETON PÉRIMÉ N'EST PAS UNE ERREUR : un `finally` qui s'exécute
  ///      après qu'une période a déjà été refermée est un cas NORMAL. L'appel
  ///      est alors simplement SANS EFFET (aucune exception), et il ne ferme
  ///      rien. Refuser bruyamment transformerait un nettoyage légitime en
  ///      incident.
  ///
  /// ★ ARB-40 §3 — CE QU'ELLE NE FAIT **PAS**, ET QUI EST LE POINT DÉCISIF :
  ///   elle ne lève JAMAIS la suspension durable. Refermer la période critique
  ///   libère une ressource technique ; cela n'autorise aucune reprise du
  ///   fonctionnement normal. Appeler cette méthode ne peut donc pas
  ///   transformer un état incohérent en état exploitable, quel que soit
  ///   l'endroit d'où elle est appelée — `finally` compris.
  void reparer(JetonSuspension jeton) {
    if (!_suspendu) return;
    // ★ ARB-40 §5 — SEUL LE PROPRIÉTAIRE DE LA PÉRIODE COURANTE LA REFERME.
    //   Un jeton périmé sort ici, sans effet et sans bruit.
    if (!identical(jeton._coordination, this) ||
        !jeton.estDeLaPeriodeCourante) {
      if (kDebugMode) {
        debugPrint('[Coordination] reparer() IGNORÉ : jeton périmé '
            '(génération ${jeton._generation}, courante $_generationPeriode) '
            '— la période en cours n\'est pas refermée par un tiers');
      }
      return;
    }
    _suspendu = false;
    _motifSuspension = null;
    if (kDebugMode) {
      debugPrint('[Coordination] période critique REFERMÉE'
          '${_suspenduDurablement ? " (SUSPENSION DURABLE MAINTENUE)" : ""}');
    }
  }

  /// ★ ARB-40 §1 (catégorie D) — POSE UNE SUSPENSION DURABLE.
  ///
  /// À appeler UNIQUEMENT quand l'intégrité n'est plus garantie : retour
  /// arrière échoué, ou resynchronisation partielle. JAMAIS sur un refus avant
  /// écriture (`ARB-40` §1 catégorie A) — un fichier simplement invalide ne
  /// doit pas condamner l'application.
  ///
  /// ⚠️ Elle est CUMULATIVE et IDEMPOTENTE : le premier motif posé est
  ///    conservé, un second appel ne remplace rien et ne lève rien. Un motif
  ///    plus récent écraserait le motif d'origine, donc la trace de la
  ///    première incohérence — c'est précisément ce qu'il ne faut pas perdre.
  void suspendreDurablement({
    required String motif,
    required String origine,
  }) {
    if (_suspenduDurablement) {
      if (kDebugMode) {
        debugPrint('[Coordination] suspension durable DÉJÀ active '
            '($_motifSuspensionDurable) : nouveau motif « $motif » ignoré, '
            'la trace de l\'incohérence d\'origine est conservée');
      }
      return;
    }
    _suspenduDurablement = true;
    _motifSuspensionDurable = '$motif [origine: $origine]';
    _dateSuspensionDurable = DateTime.now();
    suspensionDurable.value = true;
    if (kDebugMode) {
      debugPrint('[Coordination] ⛔ SUSPENSION DURABLE posée : '
          '$_motifSuspensionDurable');
    }
  }

  /// ★ ARB-40 §5 — LÈVE LA SUSPENSION DURABLE, APRÈS VALIDATION.
  ///
  /// ⚠️ RÉSERVÉ AU RESPONSABLE DE LA RÉCUPÉRATION. Aucun producteur, aucun
  ///    minuteur, aucun écran ne doit l'appeler : ce serait une libération
  ///    arbitraire, exactement ce qu'ARB-40 §3 interdit.
  ///
  /// Rend `true` si une suspension a effectivement été levée, `false` s'il n'y
  /// avait rien à lever. Un appel sans effet n'est pas une erreur — mais il ne
  /// doit jamais être présenté comme une validation.
  bool leverSuspensionDurable({required String par}) {
    if (!_suspenduDurablement) return false;
    final motif = _motifSuspensionDurable;
    _suspenduDurablement = false;
    _motifSuspensionDurable = null;
    _dateSuspensionDurable = null;
    suspensionDurable.value = false;
    if (kDebugMode) {
      debugPrint('[Coordination] ✅ suspension durable LEVÉE par $par '
          '(motif était : $motif)');
    }
    return true;
  }

  /// Exécute [action] dans une période critique, en refermant TOUJOURS.
  ///
  /// Rend le résultat de [action] ET l'éventuelle erreur de libération, pour
  /// qu'un échec de refermeture ne soit jamais silencieux.
  Future<T> pendantPeriodeCritique<T>({
    required String motif,
    required Future<T> Function() action,
    Duration delai = delaiAttenteEcritures,
  }) async {
    final jeton = await suspendre(motif: motif, delai: delai);
    try {
      return await action();
    } finally {
      reparer(jeton);
    }
  }

  /// ★ ARB-40 §5 — FABRIQUE UN SECOND JETON POUR LA PÉRIODE COURANTE.
  ///
  /// ⚠️ RÉSERVÉ AUX TESTS, ET C'EST DÉLIBÉRÉ : en production, `suspendre()`
  ///    refuse une seconde ouverture, donc il n'existe jamais deux jetons
  ///    distincts pour une même période. Cette fabrique sert UNIQUEMENT à
  ///    pouvoir démontrer qu'un jeton ÉTRANGER — actif, mais d'une autre
  ///    identité — ne peut pas recouvrir un périmètre déjà ouvert.
  ///
  ///    Sans elle, la preuve C1 serait impossible : on ne pourrait pas
  ///    construire l'« autre jeton » dont on veut montrer le refus.
  @visibleForTesting
  JetonSuspension jetonDeTestPourLaPeriodeCourante() =>
      JetonSuspension._(this, _generationPeriode);

  /// Remet le compteur à zéro. Réservé aux tests : une écriture perdue dans un
  /// test laisserait le compteur bloqué pour tous les suivants.
  @visibleForTesting
  void reinitialiserPourTest() {
    _ecrituresEnVol = 0;
    _suspendu = false;
    _motifSuspension = null;
    _nbRefus = 0;
    _nbImbrications = 0;
    _suspenduDurablement = false;
    _motifSuspensionDurable = null;
    _dateSuspensionDurable = null;
    _nbRefusDurable = 0;
    _nbImbrications = 0;
    suspensionDurable.value = false;
    // ★ ARB-40 §5 — LA REMISE À ZÉRO EST UNE EXPIRATION TOTALE.
    //   Les jetons délivrés avant elle portent une génération qui ne pourra
    //   plus jamais être courante : ils sont définitivement inertes. Sans
    //   cette ligne, un jeton oublié par un test précédent resterait valable
    //   pour la période suivante — l'inverse de ce que cette file vérifie.
    _generationPeriode++;
  }
}
