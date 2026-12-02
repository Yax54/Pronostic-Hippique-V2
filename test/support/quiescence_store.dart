// ═══════════════════════════════════════════════════════════════════════════
//  QUIESCENCE DU STORE DE TEST — utilité partagée du dispositif de test
//
//  ⚠️  FICHIER DE TEST UNIQUEMENT. Il ne modifie AUCUNE ligne de `lib/`.
//
//  ── POURQUOI CE FICHIER EXISTE (CHANTIER 62) ──────────────────────────────
//
//  Les trois anomalies de test recensées — **Z4-B**, **W7** et
//  **A6 (instabilité multi-parseurs T2/T3/T4)** — partagent un terrain
//  commun : plusieurs scénarios de test se succèdent dans le MÊME processus
//  et REMPLACENT le store global :
//
//      SharedPreferences.setMockInitialValues({...})   (store A → store B)
//      SharedPreferences.resetStatic();
//      SharedPreferencesStorePlatform.instance = autreStore;
//
//  Rien ne garantit, à cet instant, que des écritures engagées par le
//  scénario PRÉCÉDENT sont terminées. Pire : certaines ne sont même pas encore
//  NÉES.
//
//  ── CAUSE PROFONDE DÉMONTRÉE POUR Z4-B (mesurée, pas supposée) ────────────
//
//  Chaîne exacte :
//    `AlertService.ajouterSuivi` → `_addAlert` → `_save().ignore()`
//    (`alert_service.dart` l.1643 : écriture VOLONTAIREMENT non attendue)
//    → `_ecrireProtege` dont le PREMIER `await` est
//      `await SharedPreferences.getInstance()`, placé AVANT l'inscription au
//      registre `_ecrituresEnCours` (l.1045).
//
//  CONSÉQUENCE CHRONOLOGIQUE MESURÉE : au moment du `setMockInitialValues({})`
//  du scénario suivant, le registre `_ecrituresEnCours` est **VIDE**
//  (`nbEcrituresEnCours == 0`, mesuré) alors qu'une continuation subsiste
//  encore. Elle s'exécute APRÈS la substitution du store, écrit dans le store
//  NEUF, et le `recharger()` du scénario suivant la relit.
//
//  MESURES COMPARÉES sur un harnais de diagnostic (supprimé depuis) :
//    • sans quiescence : store du nouveau scénario = 0 entrée juste après
//      `setMock({})`, puis **1 entrée HÉRITÉE** (le pari n°7 de Z4-A) après
//      300 ms. `recharger()` en charge alors 1 au lieu de 0.
//    • avec quiescence : **0 entrée héritée**, `recharger()` → 0 entrée.
//
//  ⇒ **Un registre momentanément vide NE PROUVE PAS la quiescence.** C'est la
//    leçon centrale, et l'erreur que la première ébauche de correctif de Z4-B
//    contenait (attendre `nbEcrituresEnCours == 0` trois tours de suite).
//
//  ── CE QUE CE FICHIER N'EST PAS ──────────────────────────────────────────
//
//  Ce n'est PAS un correctif de production. La fenêtre existe bien dans
//  `_ecrireProtege`, mais elle est **fermée** par le **contrôle 2** :
//  `generation` est capturée AVANT le premier `await` et revérifiée APRÈS,
//  donc une écriture suspendue sur `getInstance()` est **rejetée** dès qu'un
//  reset a incrémenté `_generationCache`. Le test historique **V27-2**
//  (« écriture suspendue dans getInstance() : rejetée par génération »)
//  couvre exactement ce cas. En production il n'existe d'ailleurs qu'UN SEUL
//  store : une écriture retardée y écrit la vérité de l'application.
//
//  ⇒ Le défaut est propre au HARNAIS, qui remplace le store global sans
//    attendre. Aucune règle métier n'est touchée ici.
//
//  ── GARANTIE FOURNIE : EFFECTIVE, PAS ARBITRAIRE ─────────────────────────
//
//  On n'attend pas « un délai fixe ». On exige la **stabilité observée du
//  contenu réel du store** : on relève l'empreinte complète du store
//  (`getKeys()` + valeur de chaque clé), on pompe, on relève à nouveau. La
//  quiescence n'est déclarée que lorsque l'empreinte est **identique** sur
//  plusieurs relevés consécutifs ET que les registres publics d'écriture sont
//  vides. Toute écriture résiduelle modifie l'empreinte et remet le compteur
//  à zéro.
//
//  Cela capte y compris les continuations **non encore nées** : elles ne sont
//  pas dans un registre, mais leur effet sur le store est visible.
//
//  ── BORNE ET DIAGNOSTIC ──────────────────────────────────────────────────
//
//  L'attente est bornée (`maxTours`). Si la quiescence n'est pas atteinte,
//  on lève une `QuiescenceStoreNonAtteinte` **explicite** — jamais un abandon
//  silencieux, jamais un `skip`, jamais une assertion affaiblie.
//
//  ── COMPATIBILITÉ `test()` / `testWidgets()` — MESURÉE, PAS POSTULÉE ─────
//
//  1) `testWidgets` (zone `FakeAsync`) : aucun `Timer` n'y avance sans action
//     du test. Le helper accepte donc un `WidgetTester` ; quand il est fourni,
//     chaque tour passe par `tester.pump(pas)`. Aucune zone nouvelle n'est
//     créée et `runAsync` n'est PAS utilisé : ouvrir une zone réelle pendant
//     que du code applicatif est suspendu dans la zone factice produirait un
//     entrelacement qui n'existe dans aucune exécution réelle.
//
//  2) `test()` d'un fichier ayant appelé
//     `TestWidgetsFlutterBinding.ensureInitialized()` : le corps du test
//     s'exécute dans la zone racine, le temps y est RÉEL. Mesuré : un
//     `Future.delayed(200 ms)` y rend la main après **203 ms réels**. Le helper
//     fonctionne donc sans `tester:` — et il NE FAUT PAS passer un
//     `WidgetTester` là où il n'y en a pas.
//
//  ── CAS DU PREMIER SCÉNARIO (aucun store de test encore installé) ────────
//
//  Deux constats MESURÉS, tous deux structurants :
//
//  a) Hors `testWidgets`, `SharedPreferences.getInstance()` lève
//     `MissingPluginException` (« No implementation found for method getAll on
//     channel plugins.flutter.io/shared_preferences ») tant qu'aucun store de
//     test n'a été installé. Un helper qui interrogerait le store sans garde
//     ferait échouer le PREMIER scénario de tout fichier.
//
//  b) Sous `testWidgets` (zone `FakeAsync`), le même appel ne lève RIEN et ne
//     rend JAMAIS la main : la réponse d'un `MethodChannel` emprunte le vrai
//     event loop, que `FakeAsync` ne pompe pas. Mesuré : le test W1 a été
//     suspendu jusqu'au délai global (« did not complete »). C'est le même
//     piège que celui déjà documenté dans
//     `b1_t12_lot2c_badge_widget_test.dart` (l.177-181).
//
//  ⇒ La disponibilité est donc testée de façon PUREMENT SYNCHRONE, par le type
//    du store installé ([storeDeTestInstalle]) : aucun `await`, aucun canal,
//    donc aucun risque de suspension. Quand aucun store de test n'est installé,
//    il n'existe rien à contaminer — les écritures applicatives échoueraient de
//    toute façon (`MissingPluginException`) — et l'attente est simplement
//    conclusive.
// ═══════════════════════════════════════════════════════════════════════════

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:shared_preferences_platform_interface/method_channel_shared_preferences.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_platform_interface.dart';

/// Levée lorsque la quiescence du store n'est pas obtenue dans la borne.
///
/// Volontairement BRUYANTE : masquer une écriture encore active produirait un
/// faux vert, exactement ce que le chantier 62 doit éliminer.
class QuiescenceStoreNonAtteinte implements Exception {
  QuiescenceStoreNonAtteinte(this.message, {required this.tours});

  final String message;
  final int tours;

  @override
  String toString() =>
      'QuiescenceStoreNonAtteinte après $tours tour(s) : $message';
}

/// Sentinelle rendue par [empreinteStore] quand aucun store de test n'est
/// installé.
const String empreinteStoreIndisponible = '<aucun-store-de-test-installe>';

/// `true` si un store de test est réellement installé.
///
/// PUREMENT SYNCHRONE, et c'est délibéré : interroger la disponibilité par
/// `SharedPreferences.getInstance()` suspendrait `testWidgets` pour toujours
/// (voir le bloc de documentation ci-dessus, constat b).
///
/// Le seul store qui ne soit pas un store de test est celui du canal par
/// défaut ; tant qu'il est en place, aucun test n'a pu écrire via un store
/// simulé.
bool storeDeTestInstalle() => SharedPreferencesStorePlatform.instance
    is! MethodChannelSharedPreferencesStore;

/// Empreinte complète et déterministe du store courant.
///
/// Toutes les clés sont relevées, pas seulement celles d'un service : une
/// écriture résiduelle d'un service non instrumenté doit aussi être vue.
///
/// Rend [empreinteStoreIndisponible] si aucun store de test n'est installé (voir
/// [storeDeTestInstalle]).
Future<String> empreinteStore() async {
  // Garde SYNCHRONE avant tout appel asynchrone : c'est elle qui évite la
  // suspension définitive sous `FakeAsync`.
  if (!storeDeTestInstalle()) return empreinteStoreIndisponible;

  final SharedPreferences prefs = await SharedPreferences.getInstance();
  await prefs.reload();
  final cles = prefs.getKeys().toList()..sort();
  final tampon = StringBuffer();
  for (final k in cles) {
    // `get` rend la valeur typée ; on la sérialise par son `toString`, ce qui
    // suffit à détecter un CHANGEMENT — on ne compare pas des sémantiques.
    tampon.writeln('$k=${prefs.get(k)}');
  }
  return tampon.toString();
}

/// Attend que le store de test soit RÉELLEMENT au repos.
///
/// À appeler **AVANT** toute substitution du store
/// (`SharedPreferences.setMockInitialValues`, `resetStatic`,
/// changement de `SharedPreferencesStorePlatform.instance`).
///
/// [registresVides] doit rendre `true` quand les registres publics d'écriture
/// des services instrumentés sont vides. Passer une liste vide est accepté :
/// la stabilité de l'empreinte reste alors la seule preuve, et elle suffit à
/// détecter une écriture résiduelle.
///
/// [requisRelevesStables] nombre de relevés consécutifs identiques exigés.
/// 3 par défaut : un seul relevé identique ne distingue pas « déjà fini » de
/// « pas encore commencé ».
///
/// ── CE QUE CHAQUE TOUR GARANTIT (ordre des opérations) ────────────────────
///
/// 1. on AVANCE le temps d'un pas (`pump` ou `delayed`) — c'est ce qui laisse
///    progresser les continuations suspendues ;
/// 2. on évalue les [registresVides] ;
/// 3. on relève l'empreinte complète.
///
/// Conséquence assumée : une écriture qui se déroulerait ENTRE l'étape 2 et
/// l'étape 3 rendrait `registresOk == true` avec une empreinte neuve. Elle ne
/// peut alors pas produire un faux vert, car cette empreinte neuve est
/// précisément ce que le relevé suivant devra égaler ; il faudra donc
/// seulement qu'elle reste stable un tour de plus. Aucune fenêtre ne
/// conduit à déclarer quiescent un store en mouvement.
Future<void> attendreQuiescenceStore({
  WidgetTester? tester,
  List<bool Function()> registresVides = const [],
  int requisRelevesStables = 3,
  int maxTours = 400,
  Duration pas = const Duration(milliseconds: 5),
}) async {
  // Aucun store de test installé ⇒ aucune observation possible, aucune écriture
  // résiduelle observable, donc rien à attendre (cas du 1er scénario d'un
  // fichier). Ce n'est pas un contournement : il n'y a pas de store à
  // contaminer. Un pas reste effectué pour laisser tourner les micro-tâches
  // déjà en file.
  if (!storeDeTestInstalle()) {
    if (tester != null) {
      await tester.pump(pas);
    } else {
      await Future<void>.delayed(pas);
    }
    return;
  }

  String? precedente;
  var stables = 0;
  var tours = 0;

  Future<void> avancer() async {
    if (tester != null) {
      await tester.pump(pas);
    } else {
      await Future<void>.delayed(pas);
    }
  }

  while (tours < maxTours) {
    await avancer();
    tours++;

    final registresOk = registresVides.every((vide) => vide());
    final courante = await empreinteStore();

    if (registresOk && courante == precedente) {
      stables++;
      if (stables >= requisRelevesStables) return;
    } else {
      stables = 0;
    }
    precedente = courante;
  }

  throw QuiescenceStoreNonAtteinte(
    'le store a encore changé sur les $maxTours derniers tours, ou un '
    'registre d\'écriture est resté non vide. '
    'registres=${registresVides.map((f) => f()).toList()}',
    tours: tours,
  );
}
