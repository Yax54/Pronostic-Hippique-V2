// ═══════════════════════════════════════════════════════════════════════════
//  G.58 — RATTRAPAGE AU DÉMARRAGE DES RÉSULTATS OFFICIELS DÉJÀ PERSISTÉS
//
//  ── LE DÉFAUT MESURÉ QUE CE MODULE FERME ──────────────────────────────────
//
//  L'amorçage prépare les services DANS CET ORDRE :
//
//      `IaMemoryService.init()`            (prépare le magasin de calibration)
//      `ArriveeOfficielleService.charger()`  ⇒ REJOUE la file d'attente L0
//      `_effetsDeDemarrage()`              ⇒ installe l'écouteur (G.53)
//
//  Or `publierResultatOfficielPersiste` (G.52) commence par :
//
//      `final e = _ecouteurResultatOfficielPersiste; if (e == null) return;`
//
//  `[DÉRIVÉ]` Un résultat officiel confirmé PENDANT le rejeu de `charger()`
//  — c'est-à-dire écrit sur le disque, donc DURABLE — est donc publié alors
//  que l'écouteur vaut encore `null`. Le fait est établi, la notification est
//  perdue : aucun déclenchement n'est compté. Le même trou existe pour toute
//  interruption survenue ENTRE la confirmation de l'écriture et le traitement
//  de la notification (arrêt du processus, panne pendant le travail).
//
//  ── CE QUE CE MODULE EST, ET CE QU'IL N'EST PAS ───────────────────────────
//
//  C'est un RATTRAPAGE : il relit ce qui est DÉJÀ PERSISTÉ et le REJOUE AU
//  GESTIONNAIRE EXISTANT.
//
//    · ce n'est PAS un second moteur : il n'écrit aucune formule, ne calcule
//      aucun β, ne décide ni du plancher de 2 000 courses ni du déclencheur
//      statistique — ces décisions restent ENTIÈREMENT dans le module validé,
//      atteint par la même fonction déjà liée (`recalibrerDepuisObservationsConservees`) ;
//    · ce n'est PAS un second stockage : il LIT `ArriveeOfficielleService` (L0)
//      et `ResultatOfficielRepository` (L1), et rien d'autre. Aucune clé
//      n'est créée, aucun historique parallèle n'existe ;
//    · ce n'est PAS une nouvelle cadence : aucun minuteur, aucun `Timer`,
//      aucune périodicité. Le rattrapage a lieu à l'amorçage, une fois ;
//    · ce n'est PAS un second déclencheur : il ne fait que ré-alimenter le
//      gestionnaire par le MÊME point d'entrée que la notification, en
//      respectant la MÊME déduplication (`clesVues`) et la MÊME empreinte de
//      corpus (`empreinteCorpus`).
//
//  ── LA DÉDUPLICATION EST CELLE DU GESTIONNAIRE, PAS UNE SECONDE ───────────
//
//  `[DÉMONTRÉ]` `surPublication` forme la clé `'${fait.mois}/${fait.courseKey}'`
//  et l'ajoute à `_enAttenteDeTraitement` (un `Set`), puis `traiter` écarte
//  toute clé déjà présente dans `_clesVues`. Ce module emploie donc
//  EXACTEMENT le format `mois/courseKey` de L0 et de L1 : la clé d'un fait
//  rejoué au démarrage est IDENTIQUE à celle d'un fait publié en direct, ce
//  qui interdit tout double comptage.
//
//  ── AUCUNE FENÊTRE DE PERTE ENTRE L'ÉCOUTEUR ET LE RATTRAPAGE ─────────────
//
//  Le rattrapage est un simple appel `surPublication` par fait : il est
//  SYNCHRONE et ne peut pas être « manqué » par le gestionnaire (un
//  gestionnaire déjà en cours empile la clé et se re-sert UNE fois à la fin,
//  mécanisme déjà mesuré en G.54). L'ordre recommandé par l'appelant est :
//  rattraper, PUIS installer — mais l'inverse serait aussi correct, car les
//  deux opérations alimentent le même `Set` et le même verrou.
//
//  ⚠️ Ce fichier n'importe NI `recalibration_dynamique.dart`, NI
//     `service_recalibration_dynamique.dart`. Il ne connaît que le geste
//     « signaler un fait » — pas la mathématique qui le suit.
// ═══════════════════════════════════════════════════════════════════════════

import 'arrivee_officielle_service.dart' show ArriveeOfficielleService;
import 'declenchement_recalibration_production.dart'
    show DeclenchementRecalibrationProduction;
import 'resultat_officiel_publie.dart' show ResultatOfficielPersiste;
import 'resultat_officiel_repository.dart'
    show EntreeResultatOfficiel, ResultatOfficielRepository;

/// Le bilan du rattrapage. **Ce qui est compté est ce qui a été REJOUÉ.**
///
/// Les quatre nombres sont tenus séparément parce qu'ils répondent à des
/// questions différentes : savoir combien de faits existent (`total`), combien
/// ont été réellement portés au gestionnaire (`rejoues`), et combien étaient
/// déjà connus de lui (`dejaConnus`). Aucun n'est déduit d'un autre.
class BilanRattrapageDeclenchement {
  const BilanRattrapageDeclenchement({
    required this.total,
    required this.rejoues,
    required this.dejaConnus,
    required this.refuseBarriere,
    required this.motif,
  });

  /// Faits persistés recensés dans L0 ∪ L1.
  final int total;

  /// Faits effectivement signalés au gestionnaire.
  final int rejoues;

  /// Faits déjà présents dans `clesVues` — donc déjà traités par le passé.
  final int dejaConnus;

  /// `true` si la barrière (réinitialisation / restauration) a interrompu le
  /// rattrapage : rien n'a été signalé.
  final bool refuseBarriere;

  /// Motif lisible, ou `null` quand le rattrapage s'est déroulé normalement.
  final String? motif;

  @override
  String toString() => 'BilanRattrapageDeclenchement(total: $total, '
      'rejoues: $rejoues, dejaConnus: $dejaConnus, '
      'refuseBarriere: $refuseBarriere, motif: $motif)';
}

/// Recense les résultats officiels DÉJÀ PERSISTÉS, sans en inventer aucun.
///
/// ── LES DEUX SOURCES, ET ELLES SEULES ────────────────────────────────────
///
///   · **L0** (`ArriveeOfficielleService`) : les shards mensuels CHARGÉS en
///     mémoire. On n'énumère que ce que le service tient pour établi :
///     `estCharge` doit être vrai, sinon on ne prétend rien lire. La FILE
///     D'ATTENTE (`clesEnAttente`) n'est PAS énumérée : une entrée en file
///     n'est pas un résultat confirmé, la faire déclencher serait un
///     déclenchement prématuré.
///   · **L1** (`ResultatOfficielRepository`) : `toutesLesEntrees`.
///
/// ⚠️ L'énumération L0 passe par `clesDuMois` — accesseur en LECTURE SEULE
///    publié par L0 lui-même (G.58) : le format de stockage reste connu du
///    seul service qui l'écrit. Ce module ne lit jamais `SharedPreferences`.
///
/// ⚠️ Les deux couches sont lues SÉPARÉMENT : la panne de l'une ne masque
///    jamais l'autre, et aucune clé n'est fabriquée pour compenser.
Future<Set<String>> recenserResultatsOfficielsPersistes() async {
  final Set<String> cles = <String>{};

  // ── L0 : shards mensuels réellement chargés ────────────────────────────
  try {
    final ArriveeOfficielleService l0 = ArriveeOfficielleService.instance;
    if (l0.estCharge) {
      for (final String mois in l0.moisConnus) {
        for (final String courseKey in l0.clesDuMois(mois)) {
          cles.add('$mois/$courseKey');
        }
      }
    }
  } catch (_) {
    // Une lecture L0 défaillante ne doit pas empêcher la lecture L1 : les
    // deux couches sont indépendantes. Rien n'est inventé pour compenser.
  }

  // ── L1 : entrées du dépôt officiel ────────────────────────────────────
  try {
    for (final EntreeResultatOfficiel e
        in ResultatOfficielRepository.instance.toutesLesEntrees) {
      final String? mois = e.identite.mois;
      if (mois == null) continue;
      cles.add('$mois/${e.identite.courseKey}');
    }
  } catch (_) {
    // Idem : une panne de L1 ne fabrique aucune clé.
  }

  return cles;
}

/// Rattrape, AU DÉMARRAGE, les résultats officiels déjà persistés.
///
/// ── L'ORDRE, ET POURQUOI IL N'OUVRE AUCUNE FENÊTRE ─────────────────────────
///
/// L'appelant installe l'écouteur **puis** appelle cette fonction — ou
/// l'inverse : les deux opérations alimentent le MÊME `Set` du gestionnaire et
/// le MÊME verrou. Un fait publié entre les deux est donc soit rejoué par le
/// rattrapage (même clé), soit compté par la notification : jamais perdu, et
/// jamais compté deux fois puisque la clé est identique et la déduplication
/// appartient au gestionnaire.
///
/// ── CE QU'ELLE N'EXÉCUTE PAS ELLE-MÊME ────────────────────────────────────
///
/// Elle n'appelle AUCUNE fonction de recalibration : elle se contente de
/// `surPublication`. Le gestionnaire décide ensuite — plancher, déclencheur,
/// empreinte, cohérence — exactement comme pour une notification en direct.
///
/// ⚠️ Elle ne bloque pas le démarrage : elle n'attend aucun travail lourd, et
///    `surPublication` est SYNCHRONE (il ne fait qu'empiler des clés).
Future<BilanRattrapageDeclenchement> rattraperDeclenchementsAuDemarrage({
  required DeclenchementRecalibrationProduction gestionnaire,
  required bool Function() resetEnCours,
}) async {
  // ① La barrière est lue ICI : une réinitialisation ou une restauration
  //    inachevée ne doit voir AUCUN déclenchement prématuré.
  if (resetEnCours()) {
    return const BilanRattrapageDeclenchement(
      total: 0,
      rejoues: 0,
      dejaConnus: 0,
      refuseBarriere: true,
      motif: 'réinitialisation ou restauration en cours : aucun rattrapage',
    );
  }

  final Set<String> cles = await recenserResultatsOfficielsPersistes();

  // ② Relecture de la barrière APRÈS l'énumération : elle a pu se lever
  //    pendant l'await. Un rattrapage qui traverserait une barrière levée
  //    entre-temps serait exactement le déclenchement prématuré à éviter.
  if (resetEnCours()) {
    return BilanRattrapageDeclenchement(
      total: cles.length,
      rejoues: 0,
      dejaConnus: 0,
      refuseBarriere: true,
      motif: 'barrière levée pendant l\'énumération : aucun rattrapage',
    );
  }

  int rejoues = 0;
  int dejaConnus = 0;
  for (final String cle in cles) {
    final int sep = cle.indexOf('/');
    if (sep <= 0 || sep >= cle.length - 1) continue;
    final String mois = cle.substring(0, sep);
    final String courseKey = cle.substring(sep + 1);
    if (gestionnaire.clesVues.contains(cle)) {
      dejaConnus++;
      continue;
    }
    gestionnaire.surPublication(ResultatOfficielPersiste(
      mois: mois,
      courseKey: courseKey,
      // ⚠️ La source dit d'où vient le FAIT REJOUÉ, pas qui le rejoue. Le
      //    gestionnaire ne s'en sert pas pour décider (champ de traçabilité).
      source: 'rattrapage',
    ));
    rejoues++;
  }

  return BilanRattrapageDeclenchement(
    total: cles.length,
    rejoues: rejoues,
    dejaConnus: dejaConnus,
    refuseBarriere: false,
    motif: null,
  );
}
