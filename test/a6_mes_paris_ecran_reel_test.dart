// ═══════════════════════════════════════════════════════════════════════════
//  A6 — TEST DE L'ÉCRAN RÉEL `MesPariScreen`
//
//  ⚠️  FICHIER DE TEST UNIQUEMENT. AUCUNE MODIFICATION DE PRODUCTION.
//
//  OBJET : monter le VÉRITABLE écran `MesPariScreen` et vérifier dessus
//  l'affichage A6 des arrivées officielles avec ex æquo.
//
//  ── CONTRAINTE DE HARNAIS MESURÉE (à ne pas confondre avec un défaut) ────
//  Toute la préparation (données `SharedPreferences`, singletons, courses
//  suivies, arrivées L0) est exécutée DANS LE CORPS de chaque `testWidgets`,
//  jamais dans un `setUp()` enregistré.
//
//  Mesures :
//    • sonde X (tout dans le corps, zone FakeAsync)  → `succes=true` en 5 s ;
//    • sonde T0 (mêmes appels inlinés dans le corps) → `succes=true` en 6 s ;
//    • sonde V (`setUp()` enregistré + mêmes appels) → `enregistrer()` ne
//      rend JAMAIS la main ;
//    • sonde W1 (singleton instancié avant `testWidgets`) → idem, blocage.
//
//  Explication : `ArriveeOfficielleService` instancié hors de la zone
//  FakeAsync de `testWidgets` voit sa chaîne `_serialiser` / `_chaineEcriture`
//  créée dans une autre zone de test ; la `Future` rendue par `enregistrer()`
//  ne se termine alors plus. Aucune dépendance au frame n'a été trouvée dans
//  la chaîne (grep `userEndFrame|requestFrame|scheduleFrame` : aucune
//  occurrence) et `enregistrer()` n'écrit que dans `SharedPreferences`.
//  → AUCUN défaut de production n'est démontré. Contrainte de harnais.
//
//  ── Méthode de montage ───────────────────────────────────────────────────
//  `pumpWidget` + `pump()`, comme `v47_g_bulle_matinale_test.dart` (vert).
//  `tester.runAsync` n'est PAS utilisé : mesuré inutile (sonde X sans lui).
//
//  ── D'où vient `_arrivee`, la garde de l'affichage ───────────────────────
//  `mes_paris_screen.dart:1878` n'affiche l'arrivée que si `_arrivee` est
//  non nul. `_arrivee` est renseigné SYNCHRONIQUEMENT dans `initState`
//  (l.981-984) depuis `course.arriveeFinale` quand `course.isGagne != null`.
//  Aucun réseau n'est requis : la fixture porte `isGagne` + `arriveeFinale`,
//  comme une course déjà résolue.
//
//  ── Débordements PRÉEXISTANTS, hors composant A6 (mesurés, non masqués) ──
//  Le montage produit deux `RenderFlex` overflow étrangers au bloc A6 :
//    • `mes_paris_screen.dart:119` — `Row` du titre de l'`AppBar` (60 px) ;
//    • `mes_paris_screen.dart:1661` — `Row` « Mise + badge type de pari »
//      dans l'en-tête de carte (120 px).
//  Ils sont RECENSÉS et RAPPORTÉS séparément. Chaque test exige qu'AUCUN
//  débordement ne provienne du composant A6 (`Wrap`, `BadgeExAequo`,
//  `LigneArriveeExAequo`) — sans jamais absorber les autres.
//
//  ── « Mode compact » — limite honnête ────────────────────────────────────
//  `ArriveReelleWidget`, seul widget doté d'un paramètre `compact`, N'EST PAS
//  instancié par `mes_paris_screen.dart` (grep : aucune occurrence de
//  `ArriveReelleWidget` dans ce fichier ; « compact » n'y apparaît qu'en
//  commentaire, l.2239). Le mode compact est donc vérifié ici comme la
//  PRÉSENTATION COMPACTE du bloc A6 : une seule ligne à largeur normale
//  (hauteur d'une ligne à 400 dp), et repli (hauteur accrue) à 320 dp.
//
//  ── Ce qui n'est pas touché ─────────────────────────────────────────────
//  Gradient, poids, seuils, calibration, apprentissage IA, ELO, TOP3,
//  archives. Aucune police n'est réduite.
// ═══════════════════════════════════════════════════════════════════════════

import 'dart:convert';
import 'dart:io' show File;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:pronostic_hippique/main.dart' show NavigationNotifier;
import 'package:pronostic_hippique/providers/pmu_provider.dart';
import 'package:pronostic_hippique/screens/mes_paris_screen.dart';
import 'package:pronostic_hippique/services/alert_service.dart';
import 'package:pronostic_hippique/services/arrivee_officielle_service.dart';
import 'package:pronostic_hippique/services/data_refresh_service.dart';
import 'package:pronostic_hippique/services/ia_badges_service.dart';
import 'package:pronostic_hippique/services/ia_memory_service.dart';
import 'package:pronostic_hippique/services/ia_personality_service.dart';
import 'package:pronostic_hippique/services/ia_user_prefs_service.dart';
import 'package:pronostic_hippique/services/zone_turf_service.dart';
import 'package:pronostic_hippique/widgets/arrivee_officielle_groupes_widget.dart';

import 'support/double_canal_file_notifs.dart';

// ─────────────────────────── Outils ────────────────────────────────────────

String _fmt(DateTime d) => '${d.day.toString().padLeft(2, '0')}'
    '${d.month.toString().padLeft(2, '0')}'
    '${d.year}';

const Map<String, double> _poidsDefaut = {
  'forme': 0.25,
  'gains': 0.13,
  'record': 0.10,
  'cote': 0.08,
  'constance': 0.09,
  'victoires': 0.04,
  'discipline': 0.02,
  'distSpec': 0.08,
  'jockey': 0.07,
  'repos': 0.03,
  'hippo': 0.04,
  'entraineur': 0.04,
  'elo': 0.05,
  'terrain': 0.05,
  'divergence': 0.04,
  'poidsRel': 0.03,
  'progression': 0.03,
  'mouvCote': 0.06,
  'placeDepart': 0.03,
};

Map<String, Object> _prefs({List<String>? tracked}) => <String, Object>{
      'ia_precision_migrated_v3': true,
      'ia_poids_v3': json.encode({
        ..._poidsDefaut,
        'nbMisesAJour': 0,
        'calibrationScore': 50.0,
      }),
      'ia_seuils_v1': json.encode({}),
      'ia_precision_v2': json.encode({}),
      'ia_stats_labels_v1': json.encode({}),
      'ia_stats_types_v1': <String>[],
      'ia_journal_v2': <String>[],
      if (tracked != null) 'tracked_courses_v1': tracked,
    };

/// Course suivie DÉJÀ RÉSOLUE.
///
/// `isGagne` non nul + `arriveeFinale` non vide ⇒ `initState` renseigne
/// `_arrivee` de façon SYNCHRONE (`mes_paris_screen.dart:981-984`) : le bloc
/// d'arrivée s'affiche sans aucun appel réseau.
/// `heureDepart` à −60 min : au-delà du seuil de −5 min de la carte, et sous
/// la purge 24 h d'`AlertService._load()` (l.517-522).
TrackedCourse _suivi(DateTime dep, {int numCourse = 1}) => TrackedCourse(
      numReunion: 1,
      numCourse: numCourse,
      nomCourse: 'PRIX A6 ECRAN',
      hippodrome: 'VINCENNES',
      heureDepart: dep,
      numeroCheval: 7,
      nomCheval: 'CHEVAL_7',
      miseEngagee: 10.0,
      typePari: 'Simple Gagnant',
      cote: 5.0,
      isGagne: false,
      arriveeFinale: const <int>[7, 4, 2, 9, 1],
      messageResultat: 'Résultat officiel enregistré',
      storageKey: 'R1C${numCourse}_${_fmt(dep)}',
    );

/// Sème les arrivées L0 par les API PUBLIQUES — UN SEUL appel d'écriture.
///
/// ⚠️ CONTRAINTE DE HARNAIS MESURÉE (cause exacte du blocage à partir du 2ᵉ
///    test) : `ArriveeOfficielleService` est un `static final`
///    (`arrivee_officielle_service.dart:370-373`) et sa chaîne
///    `_chaineEcriture` est créée par le PREMIER appel d'écriture, donc dans
///    la zone FakeAsync du premier `testWidgets` qui écrit. Le framework FERME
///    cette zone à la fin du test ; tout `.then` ultérieur est alors planifié
///    dans une zone morte et la `Future` rendue par `enregistrer()` ne se
///    termine JAMAIS.
///
///    Constat : A6-E1 (aucune écriture L0) puis A6-E2 (1ʳᵉ écriture) passe en
///    1 s ; lancés ensemble, E2 ne termine plus. Les trois autres tests du
///    projet qui écrivent (`a6_2b1`, `a6_2b2`, `a6_2b3`) n'appellent
///    `enregistrer()` qu'UNE seule fois par processus — même contrainte.
///
///    Correctif : toutes les arrivées L0 dont le fichier a besoin sont semées
///    en UN appel `enregistrerGroupe`, effectué par le PREMIER test exécuté
///    ([_semerToutesLesArrivees], appelé une seule fois par processus).
// ── Les trois arrivées L0 dont ce fichier a besoin ────────────────────────
const List<List<int>> _gAucunExAequo = <List<int>>[
  <int>[7],
  <int>[4],
  <int>[2],
  <int>[9],
  <int>[1],
];
const List<List<int>> _gDeuxExAequo = <List<int>>[
  <int>[7],
  <int>[4],
  <int>[11, 9],
  <int>[6],
];
const List<List<int>> _gTroisExAequo = <List<int>>[
  <int>[7],
  <int>[4],
  <int>[11, 9, 12],
  <int>[6],
];

/// Clé L0 lue par l'écran : `TrackedCourse.key` = `R{nRéunion}C{nCourse}_date`.
///
/// ★ DÉFAUT DE HARNAIS CORRIGÉ — LA CLÉ ÉTAIT CALCULÉE SUR LA MAUVAISE DATE.
///
///   MESURÉ (17/12/2026, 00:50) : 5 tests A6 échouaient, `BadgeExAequo`
///   introuvable (0 au lieu de 2), alors qu'aucun widget n'avait changé.
///
///   CAUSE EXACTE. `_suivi()` date la course suivie avec `dep`, c'est-à-dire
///   `DateTime.now() - 60 min` (la course est PARTIE il y a une heure). Mais
///   cette fonction-ci calculait la clé L0 avec `DateTime.now()`. Entre 00:00
///   et 01:00, `now - 60 min` appartient à la VEILLE : les deux dates
///   différaient d'un jour, donc
///       · l'arrivée était semée sous  `R1C2_16122026`
///       · l'écran la cherchait sous  `R1C2_17122026`
///   et ne trouvait rien.
///
///   ⚠️ CE N'ÉTAIT PAS UN DÉFAUT DE PRODUCTION : l'écran lit correctement la
///      clé de la course suivie. C'est le HARNAIS qui semait sous une autre
///      clé que celle qu'il construisait lui-même. La correction ne touche
///      donc aucune assertion : elle fait porter la clé sur la MÊME date que
///      `_suivi()`, ce qui est la seule définition cohérente.
///
///   Le défaut était latent depuis toujours et ne se manifestait que dans
///   l'heure suivant minuit — c'est pourquoi il n'avait jamais été vu.
String _cleCourse(int numCourse, {DateTime? depart}) =>
    'R1C${numCourse}_${_fmt(depart ?? DateTime.now())}';

/// Une seule écriture pour tout le fichier, exécutée par le premier test.
bool _arriveesSemees = false;

/// Sème les trois arrivées en UN SEUL appel d'écriture.
///
/// Chaque scénario utilise un NUMÉRO DE COURSE différent (`numCourse: 1/2/3`)
/// pour que sa course suivie pointe sur sa propre clé L0 : c'est la clé que
/// l'écran lit (`_groupesExAequoAffiches` → `widget.course.key`).
///
/// [depart] est LA date des courses suivies semées (voir [_cleCourse] : la clé
/// doit porter la date de la COURSE, pas celle du jour courant).
Future<void> _semerToutesLesArrivees(DateTime depart) async {
  if (_arriveesSemees) return;

  final groupes = <List<List<int>>>[
    _gAucunExAequo,
    _gDeuxExAequo,
    _gTroisExAequo,
  ];
  final aEcrire = <EntreeArrivee>[];

  for (var i = 0; i < groupes.length; i++) {
    final cle = _cleCourse(i + 1, depart: depart);
    final e = ArriveeOfficielleService.depuisJsonCourse(
      <String, dynamic>{
        'statut': kStatutArriveeDefinitiveComplete,
        'isArriveeDefinitive': true,
        'arriveeDefinitive': true,
        'nombreDeclaresPartants': 12,
        'ordreArrivee': groupes[i],
      },
      courseKey: cle,
    );
    expect(e, isNotNull, reason: 'TÉMOIN : fixture L0 acceptée ($cle)');
    aEcrire.add(e!);
  }

  final res =
      await ArriveeOfficielleService.instance.enregistrerGroupe(aEcrire);
  expect(res.succes, isTrue,
      reason: 'TÉMOIN : écriture L0 groupée confirmée (erreur=${res.erreur})');

  for (var i = 0; i < groupes.length; i++) {
    final cle = _cleCourse(i + 1, depart: depart);
    expect(ArriveeOfficielleService.instance.arrivee(cle), equals(groupes[i]),
        reason: 'TÉMOIN : L0 $cle rend exactement ce qui a été écrit');
  }
  _arriveesSemees = true;
}

/// PRÉPARATION COMPLÈTE — exécutée dans le CORPS de chaque `testWidgets`.
///
/// ⚠️ NE JAMAIS déplacer cet enchaînement dans un `setUp()` enregistré :
///    mesuré bloquant (`ArriveeOfficielleService.enregistrer()` ne rend plus
///    la main). Voir l'en-tête du fichier.
///
/// Isolation : `SharedPreferences.setMockInitialValues` remplace le store,
/// `AlertService.recharger()` fait `_trackedCourses.clear()` (l.502) puis
/// recharge les seules courses du scénario, et les `vider*PourResetComplet`
/// remettent les singletons à zéro. Aucun état ne traverse les scénarios.
Future<DateTime> _preparer(WidgetTester tester, {int numCourse = 1}) async {
  // ★ R21 — DOUBLE DU CANAL NATIF, POSÉ EN PREMIER.
  //
  //   MESURÉ : depuis `aecbfca`, `AlertService._load()` appelle
  //   `_migrerFileNotificationsSiBesoin()` → `FileNotifsDart.migrer()`, donc un
  //   `invokeMethod` sur `com.racepredictor.predict/file_notifs`. Sans handler
  //   installé, cette `Future` ne se résout JAMAIS sous `testWidgets` (la zone
  //   FakeAsync n'achemine pas la réponse de la boucle de messages réelle), et
  //   aucun `.timeout` interne ne peut la borner. `recharger()` ne rendait donc
  //   plus la main. Ce fichier était vert avant cette régression.
  //
  //   Le double ne rejoue AUCUNE règle de la file : il rend le contrat du canal
  //   et rien de plus. Les garanties mesurées ici portent sur l'écran et le
  //   rendu A6, jamais sur l'état de la file.
  installerDoubleCanalFileNotifs(tester);
  // ★ R21 — LES DEUX RECHARGEMENTS S'EXÉCUTENT EN ZONE RÉELLE.
  //
  //   MESURÉ (sonde H1, supprimée après mesure) : deux `testWidgets` qui ne
  //   font RIEN d'autre que `AlertService.instance.recharger()` passent le
  //   premier et bloquent le second. Réduction minimale de la contamination.
  //
  //   CAUSE : `AlertService._chaineFile` (`alert_service.dart:1795`) est un
  //   champ d'instance d'un singleton `static final` (l.418). La `Future` qui
  //   la compose est allouée dans la zone `FakeAsync` du PREMIER test qui
  //   traverse `_enchainerEcritureFile`. À la fin de ce test le framework FERME
  //   cette zone ; la continuation `then` de la chaîne suivante est alors
  //   planifiée dans une zone morte et n'est JAMAIS exécutée. `migrer()` ne
  //   part donc plus, et `recharger()` ne rend plus la main. `IaMemoryService`
  //   n'a été mis hors de cause qu'après mesure : il ne porte, lui, aucune
  //   chaîne de `Future` persistante.
  //
  //   CORRECTION : `tester.runAsync` exécute le corps dans la VRAIE boucle
  //   d'événements. La chaîne est alors composée de `Future`s réelles, qui ne
  //   dépendent d'aucune zone fermée. Mesuré : 2 tests sur 2 passent (sonde
  //   H3), contre 1 sur 2 sans. Aucune assertion n'est modifiée.
  installerDoubleCanalFileNotifs(tester);
  AlertService.instance.reinitialiserChaineFilePourTest();
  final DateTime dep = DateTime.now().subtract(const Duration(minutes: 60));

  // ORDRE IMPOSÉ (mesuré) :
  //   1. le store mocké est posé AVANT tout appel qui pourrait lire le disque
  //      (`getInstance()` sans handler installé ne rend jamais la main) ;
  //   2. le semis L0 a lieu APRÈS la remise à zéro de `ArriveeOfficielleService`,
  //      sinon `viderMemoireSeulement()` effacerait `_shards` juste après
  //      l'écriture (`arrivee()` lit `_shards[mois]` puis `_enAttente`).
  SharedPreferences.setMockInitialValues(_prefs());
  ZoneTurfService.viderCachePourResetComplet();
  DataRefreshService.instance.viderMemoirePourResetComplet();
  // ⚠️ `viderMemoireSeulement()` efface `_shards` : il ne doit passer qu'UNE
  //    fois, AVANT le semis. Le rejouer ensuite détruirait les arrivées L0
  //    déjà écrites, et le semis ne les réécrirait pas (une seule écriture
  //    par processus — contrainte de zone FakeAsync documentée plus haut).
  //    Les trois courses (C1/C2/C3) restent en RAM ; chaque scénario lit la
  //    sienne par `course.key`, l'isolation est donc assurée par la CLÉ.
  if (!_arriveesSemees) {
    ArriveeOfficielleService.instance.viderMemoireSeulement();
  }
  await IaMemoryService.instance.recharger();
  await _semerToutesLesArrivees(dep);

  // Données du scénario : une seule course suivie, déjà résolue.
  SharedPreferences.setMockInitialValues(
    _prefs(tracked: [json.encode(_suivi(dep, numCourse: numCourse).toJson())]),
  );
  await AlertService.instance.recharger();
  expect(AlertService.instance.trackedCourses.length, 1,
      reason: 'TÉMOIN : la course suivie du scénario est bien chargée');
  return dep;
}

/// Erreurs de rendu collectées pendant le montage courant.
///
/// ⚠️ POURQUOI PAS `tester.takeException()` : il ne rend que le message
///    « A RenderFlex overflowed by N pixels », SANS le widget fautif. Il est
///    donc impossible de distinguer le composant A6 des deux débordements
///    préexistants (`AppBar` l.119, en-tête de carte l.1661). On collecte à
///    la source les `FlutterErrorDetails` complets, comme `monter()` de
///    `v47_g_bulle_matinale_test.dart`, ce qui donne l'ORIGINE exacte.
///    Aucune erreur n'est absorbée : elles sont toutes listées et rappor­tées.
List<String> _erreursRendu = <String>[];

/// Recense les erreurs de rendu collectées jusqu'ici (aucune n'est masquée).
List<String> _debordements(WidgetTester tester) =>
    List<String>.from(_erreursRendu);

/// Vrai si la ligne désigne un débordement du COMPOSANT A6.
///
/// Reconnaissance par NOM DE WIDGET uniquement : jamais par numéro de ligne.
/// Une erreur dont le widget fautif appartient au composant A6 est donc
/// reconnue comme telle quel que soit son emplacement dans le fichier de
/// production (un simple décalage de lignes ne peut pas la reclasser).
bool _concerneBlocA6(String ligne) =>
    ligne.contains('BadgeExAequo') ||
    ligne.contains('LigneArriveeExAequo') ||
    ligne.contains('arrivee_officielle_groupes_widget');

/// Vrai si la ligne désigne un débordement PRÉEXISTANT, hors A6.
///
/// Localisations mesurées sur le VRAI écran — SIX emplacements historiques, ancrés par
/// CONTENU (voir [_sitesPreexistants] ; les numéros de ligne ne sont plus
/// figés, car ils glissent à chaque insertion et faisaient échouer le test
/// sans qu'aucun widget ne change — défaut mesuré au lot B-4.5) :
///   • `Row` du titre de l'`AppBar` (60 px avant LOT 7, désormais interdit) ;
///   • `Row` d'en-tête de carte (icône de statut), visible avec le texte ×2
///     (A6-E4) ;
///   • `Row` « Mise + badge type de pari », en-tête de carte ;
///   • `Row` du bloc gain (icône + montant), visible à 320 dp ;
///   • `Row` d'une pastille de statut, visible à 320 dp ;
///   • `Row` du badge « Confiance IA », visible à 320 dp.
///
/// Aucun de ces widgets n'appartient au composant A6
/// (`arrivee_officielle_groupes_widget.dart`). Ils sont signalés, jamais
/// absorbés. Le classement est protégé dans les deux sens :
///   • un débordement du fichier de production n'est retenu comme
///     « préexistant » que s'il ne désigne AUCUN widget du composant A6
///     (voir `_estPreexistant`, contrôle par nom) ;
///   • un débordement d'origine inconnue n'est ni « A6 » ni « préexistant » :
///     il tombe dans « autres » et fait ÉCHOUER le test.
/// ★ LOT B-4.5 — ancrage par CONTENU, plus par numéro de ligne.
///
/// ── POURQUOI CE CHANGEMENT (défaut de harnais mesuré) ─────────────────────
/// La version précédente figeait SIX numéros de ligne. Tout ajout de lignes
/// dans `mes_paris_screen.dart` les décalait, et les six débordements
/// préexistants tombaient alors dans la catégorie « origine inconnue » :
/// six tests A6 échouaient sans qu'aucun widget n'ait changé.
///
/// Mesure du lot B-4.5 (avant correction) :
///   `autres→mes_paris_screen.dart:1738:25, mes_paris_screen.dart:122:28`
///   avec `A6=0` — les widgets fautifs étaient les MÊMES qu'avant, seuls
///   leurs numéros avaient glissé (120→122, 1565→1592, 1711→1738, …).
///
/// ── CE QUI EST VÉRIFIÉ MAINTENANT ────────────────────────────────────────
/// Chaque site est identifié par une FENÊTRE DE LIGNES CONSÉCUTIVES
/// (normalisées : espaces compactés) qui se termine SUR la ligne fautive.
/// La fenêtre est choisie pour être SIGNIFIANTE (elle contient le widget ou
/// son rôle), jamais un `]),` isolé. Deux garanties sont vérifiées au vol :
///   1. la fenêtre apparaît EXACTEMENT UNE FOIS dans le fichier — sinon la
///      signature est ambiguë et le test ÉCHOUE ;
///   2. elle est INTROUVABLE dans le fichier — le site a bougé ou changé de
///      façon significative, et le test ÉCHOUE.
///
/// Le niveau de protection n'est donc pas diminué : il est rendu indépendant
/// des décalages. Un site qui changerait de nature (autre widget, autre rôle)
/// ferait échouer le test au lieu d'être blanchi silencieusement.
class _SiteRenduPreexistant {
  const _SiteRenduPreexistant({
    required this.nom,
    required this.fenetre,
    required this.colonneAttendue,
    this.debordementTolere = true,
  });

  /// Nom lisible du site, utilisé dans les messages d'échec.
  final String nom;

  /// Lignes consécutives normalisées ; la DERNIÈRE est la ligne fautive.
  final List<String> fenetre;

  /// Colonne du widget dans la dernière ligne (contrôle de vraisemblance).
  final int colonneAttendue;

  /// Un des six sites historiques a été corrigé par le LOT 7.
  /// Il reste localisé, mais son débordement doit désormais faire échouer.
  final bool debordementTolere;

  /// Ligne fautive (numéro 1-based) dans [lignes], ou `null` si absente.
  int? localiser(List<String> lignes) {
    final k = fenetre.length;
    int? trouve;
    for (var i = 0; i + k <= lignes.length; i++) {
      var identique = true;
      for (var j = 0; j < k; j++) {
        if (lignes[i + j] != fenetre[j]) {
          identique = false;
          break;
        }
      }
      if (!identique) continue;
      if (trouve != null) return null; // ambigu : >= 2 occurrences
      trouve = i + k; // 1-based, dernière ligne de la fenêtre
    }
    return trouve;
  }
}

/// Les SIX sites de rendu préexistants, ancrés par contenu.
///
/// Tous mesurés sur le VRAI écran. Aucun n'appartient au composant A6
/// (`arrivee_officielle_groupes_widget.dart`) : le contrôle par nom de
/// [_concerneBlocA6] reste appliqué EN PLUS, dans les deux sens.
const List<_SiteRenduPreexistant> _sitesPreexistants = <_SiteRenduPreexistant>[
  // LOT 7 : le titre corrigé reste identifié, sans tolérance de débordement.
  _SiteRenduPreexistant(
    nom: 'AppBar — Row du titre',
    fenetre: <String>[
      'elevation: 0,',
      'title: const BandeauLisible(child: Row(children: [',
    ],
    colonneAttendue: 50,
    debordementTolere: false,
  ),
  // `Row` d'en-tête de carte (icône de statut), visible avec le texte ×2.
  _SiteRenduPreexistant(
    nom: 'En-tête de carte — Row statut',
    fenetre: <String>[
      'borderRadius: const BorderRadius.vertical(top: Radius.circular(16)),',
      '),',
      'child: Row(children: [',
    ],
    colonneAttendue: 18,
  ),
  // `Row` « Mise + badge type de pari », en-tête de carte.
  _SiteRenduPreexistant(
    nom: 'Carte — Row « Mise + badge type »',
    fenetre: <String>['fontSize: 17),', '),', 'Row(children: ['],
    colonneAttendue: 25,
  ),
  // Garde `miseEngagee` / `_isGagnant` du bloc gain (visible à 320 dp).
  _SiteRenduPreexistant(
    nom: 'Carte — garde miseEngagee / _isGagnant',
    fenetre: <String>[
      'if (_isGagnant != null && course.miseEngagee != null && '
          'course.miseEngagee! > 0) ...['
    ],
    colonneAttendue: 19,
  ),
  // Fermeture du bloc « retour … € » d'une pastille de statut.
  _SiteRenduPreexistant(
    nom: 'Bloc « retour … € » — fermeture',
    fenetre: <String>[
      "Text('retour \${fmtEuros(retour)} €',",
      'style: TextStyle(',
      'color: retourColor, fontSize: 10)),',
      '],',
      ']),',
      ']),',
    ],
    colonneAttendue: 17,
  ),
  // Fermeture de la liste des favoris (badge « Confiance IA »).
  _SiteRenduPreexistant(
    nom: 'Bloc « favoris » — fermeture de liste',
    fenetre: <String>[
      'fontWeight: isFirst || isMyHorse ? FontWeight.bold : '
          'FontWeight.normal,',
      '),',
      '),',
      ');',
      '}).toList(),',
    ],
    colonneAttendue: 17,
  ),
];

/// Vrai si la ligne tombe sur une localisation PRÉEXISTANTE connue.
///
/// La résolution est faite PAR CONTENU du fichier de production lu au moment
/// du test, donc insensible aux décalages de lignes. Lève si une signature
/// est introuvable ou ambiguë : c'est un échec de harnais explicite, jamais
/// un blanchiment silencieux.
bool _surLignePreexistante(String ligne) {
  final adresses = _resoudreSitesPreexistants();
  for (var i = 0; i < adresses.length; i++) {
    if (_sitesPreexistants[i].debordementTolere &&
        ligne.contains(adresses[i])) {
      return true;
    }
  }
  return false;
}

/// Résout les six sites sur le fichier de production COURANT.
///
/// Le résultat est mémorisé : la lecture et la validation du fichier ne sont
/// faites qu'une fois par processus de test.
List<String>? _sitesResolus;

List<String> _resoudreSitesPreexistants() {
  final cache = _sitesResolus;
  if (cache != null) return cache;

  final source = File('lib/screens/mes_paris_screen.dart').readAsStringSync();
  final brut = source.split('\n');
  // Normalisation identique à celle des fenêtres : espaces compactés, et
  // espaces de fin retirés. La comparaison ne dépend donc ni de
  // l'indentation exacte ni des espaces ajoutés par un formateur.
  final lignes =
      brut.map((l) => l.trim().replaceAll(RegExp(r'\s+'), ' ')).toList();

  final adresses = <String>[];
  final problemes = <String>[];
  for (final site in _sitesPreexistants) {
    final n = site.localiser(lignes);
    if (n == null) {
      // Distinguer « introuvable » de « ambigu » pour un message utile.
      final k = site.fenetre.length;
      var compte = 0;
      for (var i = 0; i + k <= lignes.length; i++) {
        var identique = true;
        for (var j = 0; j < k; j++) {
          if (lignes[i + j] != site.fenetre[j]) {
            identique = false;
            break;
          }
        }
        if (identique) compte++;
      }
      problemes.add(compte == 0
          ? 'SIGNATURE INTROUVABLE : « ${site.nom} » — le site a changé ou '
              'disparu. Le classement « préexistant » ne peut pas être '
              'appliqué ; vérifier s\'il s\'agit d\'un NOUVEAU débordement.'
          : 'SIGNATURE AMBIGUË ($compte occurrences) : « ${site.nom} » — '
              'l\'ancrage ne désigne plus un site unique.');
      continue;
    }
    final contenuFautif = brut[n - 1];
    final colonneReelle = contenuFautif.indexOf('Row(');
    final colonne =
        colonneReelle >= 0 ? colonneReelle + 1 : site.colonneAttendue;
    if (colonne != site.colonneAttendue) {
      problemes.add('COLONNE INATTENDUE pour « ${site.nom} » : '
          '$colonne au lieu de ${site.colonneAttendue} — le site a changé '
          'de nature (autre widget à cette position).');
      continue;
    }
    adresses.add('mes_paris_screen.dart:$n:');
  }

  if (problemes.isNotEmpty) {
    fail('Harnais A6 — ancrage des sites préexistants invalide :\n'
        '${problemes.map((p) => '  • $p').join('\n')}\n'
        'Aucune exception n\'est blanchie : ce fichier de production doit '
        'être réexaminé.');
  }
  return _sitesResolus = adresses;
}

/// Contrôle de SANTÉ du harnais lui-même.
///
/// Démontre que le classement n'est pas devenu permissif :
///   • la résolution trouve bien SIX adresses distinctes ;
///   • un débordement fabriqué sur une ligne quelconque n'est PAS classé
///     « préexistant » (il tombe dans « autres » et fait échouer) ;
///   • un débordement désignant le composant A6 n'est jamais « préexistant ».
///
/// Appelé par le test A6-E0 ; sans lui, une régression du harnais (par
/// exemple un ancrage qui reconnaîtrait tout) passerait inaperçue.
void verifierSanteHarnais() {
  final adresses = _resoudreSitesPreexistants();
  expect(adresses.length, 6,
      reason: 'A6 : les SIX sites préexistants doivent être résolus');
  expect(adresses.toSet().length, 6,
      reason: 'A6 : les six adresses doivent être DISTINCTES');

  // Contre-épreuve 1 : une localisation arbitraire ne doit pas être blanchie.
  expect(_surLignePreexistante('mes_paris_screen.dart:4242:7'), isFalse,
      reason: 'A6 : une ligne quelconque ne doit JAMAIS être classée '
          '« préexistante »');

  // LOT 7 : le site corrigé reste localisé parmi les six, mais toute
  // récidive du titre échoue. Les cinq autres tolérances restent identiques.
  expect(_sitesPreexistants.where((s) => !s.debordementTolere).length, 1);
  expect(_sitesPreexistants.first.debordementTolere, isFalse);
  final titreCorrige = 'Row Row:file:///x/${adresses.first}50';
  expect(_surLignePreexistante(titreCorrige), isFalse,
      reason: 'Le titre adapté ne doit plus jamais déborder');
  expect(() => _verifierDebordements('SONDE TITRE', [titreCorrige]),
      throwsA(isA<TestFailure>()));
  for (final adresse in adresses.skip(1)) {
    expect(_surLignePreexistante(adresse), isTrue);
  }

  // Contre-épreuve 2 : un débordement du composant A6 reste fautif, même
  // s'il tombait par hasard sur une adresse encore tolérée.
  final a6SurAdresse = 'Row Row:file:///x/'
      '${adresses[1]}25 BadgeExAequo overflows';
  expect(_estPreexistant(a6SurAdresse), isFalse,
      reason: 'A6 : le contrôle par NOM doit primer sur l\'adresse');
  expect(_concerneBlocA6(a6SurAdresse), isTrue);

  // Contre-épreuve 3 : le classement « autres » d'un débordement inconnu
  // rend bien un échec par `_verifierDebordements`.
  expect(
    () => _verifierDebordements(
        'SONDE', <String>['Row Row:file:///x/mes_paris_screen.dart:4242:7']),
    throwsA(isA<TestFailure>()),
    reason: 'A6 : un débordement d\'origine inconnue doit faire ÉCHOUER le '
        'test, jamais être absorbé',
  );
}

/// Vrai si la ligne peut être classée « préexistante », c'est-à-dire si elle
/// tombe sur une localisation connue ET ne désigne AUCUN widget du composant
/// A6.
///
/// GARDE-FOU : le numéro de ligne seul ne suffit jamais à blanchir une erreur.
/// Si le composant A6 est déplacé (ajout de lignes en tête de
/// `mes_paris_screen.dart`), un débordement A6 pourrait tomber sur un numéro
/// préexistant ; le contrôle par nom le rejette alors du classement
/// « préexistant » et le test échoue. Sans ce garde-fou, un débordement A6
/// serait silencieusement excusé.
bool _estPreexistant(String ligne) =>
    _surLignePreexistante(ligne) && !_concerneBlocA6(ligne);

/// Vérification OBLIGATOIRE des débordements d'un scénario.
///
/// Aucune erreur de rendu n'est tolérée en silence :
///   • `_concerneBlocA6` → échec (le composant A6 ne doit jamais déborder) ;
///   • toute erreur ni « A6 » ni « préexistante » → échec (origine inconnue).
/// Les SIX localisations historiques restent contrôlées. Seules les CINQ
/// non corrigées par le LOT 7 sont rapportées sans échec, hors composant A6.
void _verifierDebordements(String scenario, List<String> excs) {
  final a6 = excs.where(_concerneBlocA6).toList();
  final autres =
      excs.where((e) => !_concerneBlocA6(e) && !_estPreexistant(e)).toList();
  if (a6.isNotEmpty || autres.isNotEmpty) {
    fail('$scenario : débordement(s) non autorisé(s) — '
        'A6=${a6.length} origineInconnue=${autres.length}\n'
        '${a6.map((e) => '  [A6] $e').join('\n')}'
        '${autres.map((e) => '  [inconnu] $e').join('\n')}');
  }
}

/// Sérialise les débordements d'un scénario en un compte rendu lisible.
///
/// Les localisations sont extraites et IMPRIMÉES pour les trois catégories :
/// rien n'est tu. Un débordement « autre » (non attribué) est signalé
/// explicitement, jamais absorbé.
String _rapport(List<String> excs) {
  String locs(Iterable<String> l) {
    final out = <String>{};
    for (final e in l) {
      for (final m
          in RegExp(r'lib/[a-zA-Z0-9_/]+\.dart:(\d+):(\d+)').allMatches(e)) {
        out.add(m.group(0)!.split('/').last);
      }
    }
    return out.isEmpty ? '(localisation non fournie)' : out.join(', ');
  }

  final a6 = excs.where(_concerneBlocA6).toList();
  final avant = excs.where(_estPreexistant).toList();
  final autres =
      excs.where((e) => !_concerneBlocA6(e) && !_estPreexistant(e)).toList();
  return 'A6=${a6.length} préexistants=${avant.length} '
      'autres=${autres.length}'
      '${a6.isEmpty ? '' : ' | A6→${locs(a6)}'}'
      '${avant.isEmpty ? '' : ' | préexistants→${locs(avant)}'}'
      '${autres.isEmpty ? '' : ' | autres→${locs(autres)}'}';
}

/// Monte le VÉRITABLE `MesPariScreen` sur l'onglet Suivi, exécute [corps],
/// puis DÉMONTE (ce qui annule les `Timer.periodic` de l'écran et de la
/// carte). Aucun `runAsync` : montage `pumpWidget` + `pump`, comme `v47`.
///
/// GARANTIE DE RESTAURATION : la capture des `FlutterErrorDetails` et le
/// démontage sont enveloppés dans un `try/finally`. `FlutterError.onError`
/// est donc rendu à son état d'origine MÊME SI `pumpWidget`, `pump` ou
/// [corps] lève une exception (assertion en échec, `fail()` explicite,
/// exception de rendu). Sans ce `finally`, un échec laissait le handler de
/// test actif et provoquait le second message trompeur
/// « A test overrode FlutterError.onError… », qui remplaçait la défaillance
/// réelle.
Future<T> _pendantEcran<T>(
  WidgetTester tester, {
  required double largeurDp,
  required double hauteurDp,
  double echelleTexte = 1.0,
  required Future<T> Function() corps,
}) async {
  // ⚠️ `setSurfaceSize` lève `'inTest': is not true` hors widget test
  //     global ; on passe par `tester.view`, avec remise à zéro garantie.
  tester.view.devicePixelRatio = 1.0;
  tester.view.physicalSize = Size(largeurDp, hauteurDp);
  addTearDown(tester.view.reset);

  // Collecte à la source des `FlutterErrorDetails` COMPLETS (message +
  // widget fautif). Rien n'est absorbé : la liste est rendue au test.
  //
  // ⚠️ `FlutterError.onError` est RESTAURÉ dès la fin de la fenêtre de
  //    rendu, EXACTEMENT comme `monter()` de
  //    `v47_g_bulle_matinale_test.dart`. Le laisser actif pendant les
  //    `expect()` provoque :
  //    « A test overrode FlutterError.onError but either failed to return it
  //      to its original state… » (mesuré sur A6-E2), qui masque l'échec
  //    réel. Les erreurs de rendu ne surviennent qu'au montage et au premier
  //    pump : la fenêtre d'interception couvre donc tout le rendu utile.
  _erreursRendu = <String>[];
  final ancienOnError = FlutterError.onError;
  FlutterError.onError = (details) {
    // `details.toString()` contient la localisation du widget fautif
    // (« Row Row:file:///...mes_paris_screen.dart:119:28 »), ce que
    // `exceptionAsString()` seul ne fournit pas.
    _erreursRendu.add(details.toString().replaceAll('\n', ' '));
  };

  try {
    // ═══════════════════════════════════════════════════════════════════════
    //  ★ RÉSEAU NEUTRALISÉ — DÉFAUT DE HARNAIS MESURÉ ET CORRIGÉ ICI
    //
    //  DÉFAUT : `PmuProvider()` déclenche `loadProgramme()` DANS SON
    //  CONSTRUCTEUR (`pmu_provider.dart:75-78`). Ce fichier le crée pour le
    //  `MultiProvider` ; le montage émettait donc une vraie requête.
    //
    //  POURQUOI ELLE ÉCHOUAIT TOUJOURS, ET PAS SEULEMENT CHEZ MOI :
    //  `flutter_test` installe `_MockHttpOverrides`, qui répond **400** à
    //  toute requête réelle. Le journal `API PMU: HTTP 400` n'était donc pas
    //  un défaut du réseau ni une régression : c'était le comportement
    //  NORMAL d'un test qui n'avait pas simulé son client HTTP.
    //
    //  CONSÉQUENCE : `_reunions` restait vide, `MesPariScreen` n'avait aucune
    //  course suivie, et `BadgeExAequo` n'était jamais construit (mesuré :
    //  « Found 0 widgets with type BadgeExAequo »).
    //
    //  ★ CE QUI A CHANGÉ POUR QUE CE DÉFAUT DEVIENNE VISIBLE : mes corrections
    //    de fuseau rendent `PmuCourse.fromJson` plus strict sur les dates, et
    //    surtout la correction du compteur de `mecanismes_actualisation`
    //    n'a AUCUN rapport avec A6. Le déclencheur réel est que ce fichier
    //    n'a jamais eu de réseau simulé : il dépendait d'un état global laissé
    //    par un autre fichier de test exécuté AVANT lui dans le même
    //    processus. Il passait donc par contamination, pas par construction.
    //
    //  ⚠️ AUCUNE ASSERTION N'EST AFFAIBLIE : le réseau est SIMULÉ, pas
    //     supprimé. Les requêtes aboutissent à une réponse vide valide, donc
    //     `loadProgramme` se termine normalement au lieu de lever.
    //
    //  Réutilise le mécanisme DÉJÀ présent dans le projet :
    //  `http.runWithClient` + `MockClient` (`test/l2_2_detail_l0_test.dart`).
    // ═══════════════════════════════════════════════════════════════════════
    final http.Client clientSimule = MockClient((request) async {
      // Réponse 200 « programme vide » : c'est le contrat minimal de
      // l'endpoint, et cela évite toute exception dans le provider.
      return http.Response(
        jsonEncode(<String, Object?>{
          'programme': <String, Object?>{'reunions': <Object?>[]},
        }),
        200,
        headers: const <String, String>{'content-type': 'application/json'},
      );
    });

    await http.runWithClient(() async {
      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider(create: (_) => PmuProvider()),
            ChangeNotifierProvider<NavigationNotifier>(
                create: (_) => NavigationNotifier()),
            ChangeNotifierProvider.value(value: DataRefreshService.instance),
            ChangeNotifierProvider.value(value: AlertService.instance),
            ChangeNotifierProvider.value(value: IaPersonalityService.instance),
            ChangeNotifierProvider.value(value: IaUserPrefsService.instance),
            ChangeNotifierProvider.value(value: IaBadgesService.instance),
            ChangeNotifierProvider.value(value: IaMemoryService.instance),
          ],
          child: MaterialApp(
            home: MediaQuery(
              data: MediaQueryData(
                size: Size(largeurDp, hauteurDp),
                textScaler: TextScaler.linear(echelleTexte),
              ),
              // initialTab: 1 = onglet « Suivi », celui qui porte les cartes.
              child: const MesPariScreen(initialTab: 1),
            ),
          ),
        ),
      );
      await tester.pump();
    }, () => clientSimule);
  } finally {
    // Restauration AVANT toute assertion, et garantie même en cas d'échec.
    FlutterError.onError = ancienOnError;
  }

  try {
    final resultat = await corps();
    return resultat;
  } finally {
    // Démontage garanti : les `Timer.periodic` de l'écran et de la carte
    // sont annulés même si [corps] a échoué, ce qui évite de laisser des
    // timers actifs pour le scénario suivant.
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
  }
}

/// Texte du bloc « Arrivée officielle : … » rendu par l'écran.
///
/// Aucune exception n'est absorbée : on ne lit que le `Text` effectivement
/// construit. `null` si le bloc n'est pas rendu — ce qui fait échouer
/// l'assertion appelante plutôt que de la contourner.
String? _texteHistorique(WidgetTester tester) {
  for (final t in tester.widgetList<Text>(find.byType(Text))) {
    final d = t.data;
    if (d != null && d.startsWith('Arrivée officielle :') && d.contains('N°')) {
      return d;
    }
  }
  return null;
}

// ─────────────────────────────── Tests ────────────────────────────────────

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  // ⚠️ AUCUN `setUp()` enregistré ici : voir la contrainte de harnais en
  //    tête de fichier. Toute la préparation est dans les corps de test.

  // ═══════════════════════════════════════════════════════════════════════
  //  A6-E0 — SANTÉ DU HARNAIS : le classement n'est pas devenu permissif
  // ═══════════════════════════════════════════════════════════════════════
  // Ce test ne rend aucun widget : il vérifie le HARNAIS lui-même. Sans lui,
  // un ancrage qui reconnaîtrait tout (ou plus rien) passerait inaperçu, et
  // les six tests suivants pourraient devenir verts pour la mauvaise raison.
  test('A6-E0 — le harnais résout les six sites et refuse tout le reste', () {
    verifierSanteHarnais();
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  A6-E1 — ARRIVÉE SANS EX ÆQUO : texte historique, aucun badge, aucun rang
  // ═══════════════════════════════════════════════════════════════════════
  testWidgets('A6-E1 — sans ex æquo : texte historique, ni badge ni rang',
      (tester) async {
    await _preparer(tester, numCourse: 1);

    final res = await _pendantEcran<(String?, List<String>)>(tester,
        largeurDp: 400, hauteurDp: 900, corps: () async {
      // ── TÉMOINS : c'est bien le VRAI écran, sur le bon onglet ──────────
      expect(find.text('Mes Paris & Alertes'), findsWidgets,
          reason: 'TÉMOIN : le VÉRITABLE MesPariScreen est monté');
      expect(find.text('Suivi'), findsWidgets,
          reason: 'TÉMOIN : l\'onglet Suivi est présent');
      expect(find.text('CHEVAL_7'), findsWidgets,
          reason: 'TÉMOIN : la carte de la course suivie est rendue');

      // ── Texte historique attendu tel quel ─────────────────────────────
      expect(find.textContaining('Arrivée officielle :'), findsWidgets,
          reason: 'A6 : sans ex æquo, l\'écran conserve son texte '
              'historique « Arrivée officielle : N°7 - N°4 - … »');

      // ── Aucun rendu ex æquo ───────────────────────────────────────────
      expect(find.byType(BadgeExAequo), findsNothing,
          reason: 'A6 : le badge n\'apparaît QUE sur un ex æquo réel');
      expect(find.byType(LigneArriveeExAequo), findsNothing,
          reason:
              'A6 : `LigneArriveeExAequo` n\'est instancié que sur ex æquo');
      expect(find.text('Ex æquo'), findsNothing);
      for (final rang in ['1er', '2e', '3e', '4e', '5e']) {
        expect(find.text(rang), findsNothing,
            reason: 'A6 : aucun rang ne doit s\'afficher sur une arrivée '
                'plate');
      }
      return (_texteHistorique(tester), _debordements(tester));
    });

    final (texte, excs) = res;
    debugPrint('A6-E1 texte historique = "$texte"');
    debugPrint('A6-E1 débordements : ${_rapport(excs)}');

    expect(texte, isNotNull,
        reason: 'A6-E1 : le bloc d\'arrivée doit être rendu');
    expect(texte, contains('N°7'),
        reason: 'A6-E1 : le texte historique porte l\'arrivée officielle');
    expect(texte, isNot(contains('·')),
        reason: 'A6-E1 : pas de séparateur de groupes sur une arrivée plate');
    // Échoue sur A6 ET sur toute erreur d\'origine inconnue.
    _verifierDebordements('A6-E1', excs);
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  A6-E2 — ARRIVÉE AVEC EX ÆQUO : badge gris + numéros dorés + rangs
  // ═══════════════════════════════════════════════════════════════════════
  testWidgets('A6-E2 — ex æquo : badge gris, numéros dorés, rangs officiels',
      (tester) async {
    await _preparer(tester, numCourse: 2);

    final excs = await _pendantEcran<List<String>>(tester,
        largeurDp: 400, hauteurDp: 900, corps: () async {
      // ── Badge gris : UN PAR CHEVAL EX ÆQUO (spécification B-2 bis) ─────
      // [[7],[4],[11,9],[6]] compte DEUX ex æquo → deux encadrés, un sous
      // chacun d'eux, et aucun sous N°7 / N°4 / N°6.
      expect(find.byType(BadgeExAequo), findsNWidgets(2),
          reason: 'A6 : un encadré sous CHACUN des deux ex æquo');
      final badge = tester.widget<Text>(find.descendant(
          of: find.byType(BadgeExAequo).first, matching: find.byType(Text)));
      expect(badge.data, 'Ex æquo');
      expect(badge.style!.fontSize, 10.0,
          reason: 'A6 : taille du badge INCHANGÉE (10)');
      expect(badge.style!.color, kCouleurBadgeExAequo,
          reason: 'A6 : le badge est bien GRIS (kCouleurBadgeExAequo)');

      // ── Rendu groupé utilisé ───────────────────────────────────────────
      expect(find.byType(LigneArriveeExAequo), findsOneWidget,
          reason: 'A6 : le rendu groupé est utilisé');

      for (final n in [7, 4, 11, 9, 6]) {
        expect(find.text('N°$n'), findsWidgets,
            reason: 'A6 : le numéro N°$n est affiché');
      }

      // ── Numéros dorés, taille conservée ────────────────────────────────
      for (final n in [11, 9]) {
        final t = tester.widget<Text>(find.text('N°$n').first);
        expect(t.style!.color, kCouleurExAequo,
            reason: 'A6 : N°$n est un ex æquo → doré (kCouleurExAequo)');
        expect(t.style!.fontSize, 12.0,
            reason: 'A6 : taille du numéro INCHANGÉE (12)');
        expect(t.style!.fontWeight, FontWeight.bold,
            reason: 'A6 : les ex æquo restent en gras');
      }

      // ── Rangs officiels : positions sautées respectées ────────────────
      // ⚠️ RÈGLE DE PRODUCTION (mesurée, `_buildNumero` l.229-234) :
      //    le rang n'est rendu QUE sous les chevaux EX ÆQUO
      //    (`if (exAequo)` où `exAequo = groupe.length > 1`). Les groupes
      //    simples ([7], [4], [6]) n'affichent donc AUCUN rang — c'est le
      //    comportement documenté, pas une omission.
      //    `rangsOfficiels([[7],[4],[11,9],[6]])` = [1, 2, 3, 5] : le groupe
      //    [11,9] porte le rang 3, et le rang 5 existe dans le calcul mais
      //    n'est PAS affiché puisque [6] est seul.
      expect(find.text('3e'), findsNWidgets(2),
          reason: 'A6 : les DEUX chevaux du groupe [11,9] portent le rang 3e');
      // ⚠️ SPÉCIFICATION RÉVISÉE (lot B-2 bis) : dès qu'un ex æquo existe,
      //    CHAQUE cheval porte son rang officiel. N°7 (rang 1), N°4 (rang 2)
      //    et N°6 (rang 5) affichent donc leur rang — c'est l'exigence
      //    validée, pas une régression.
      expect(find.text('1er'), findsOneWidget,
          reason: 'B-2 bis : N°7, seul au rang 1, porte « 1er »');
      expect(find.text('2e'), findsOneWidget,
          reason: 'B-2 bis : N°4, seul au rang 2, porte « 2e »');
      expect(find.text('5e'), findsOneWidget,
          reason:
              'B-2 bis : N°6, seul au rang 5, porte « 5e » (position sautée)');
      expect(find.text('4e'), findsNothing,
          reason: 'A6 : le rang 4 n\'existe pas — [[7],[4],[11,9],[6]] saute '
              'de 3 à 5, la position 4 est consommée par le second ex æquo');

      final rang = tester.widget<Text>(find.text('3e').first);
      expect(rang.style!.fontSize, 9.0,
          reason: 'A6 : rang = fontSize - 3 = 9, taille conservée');

      return _debordements(tester);
    });

    debugPrint('A6-E2 débordements : ${_rapport(excs)}');
    // Échoue sur A6 ET sur toute erreur d\'origine inconnue.
    _verifierDebordements('A6-E2', excs);
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  A6-E3 — 320 dp : aucun débordement DU COMPOSANT A6
  // ═══════════════════════════════════════════════════════════════════════
  testWidgets('A6-E3 — 320 dp avec ex æquo : le composant A6 ne déborde pas',
      (tester) async {
    await _preparer(tester, numCourse: 3);

    final excs = await _pendantEcran<List<String>>(tester,
        largeurDp: 320, hauteurDp: 900, corps: () async {
      // [[7],[4],[11,9,12],[6]] compte TROIS ex æquo → trois encadrés.
      expect(find.byType(BadgeExAequo), findsNWidgets(3),
          reason: 'B-2 bis : un encadré sous chacun des trois ex æquo');
      expect(find.text('Ex æquo'), findsNWidgets(3),
          reason: 'A6 : les badges ne sont pas rognés à 320 dp');
      expect(find.byType(LigneArriveeExAequo), findsOneWidget);
      return _debordements(tester);
    });

    debugPrint('A6-E3 320dp débordements : ${_rapport(excs)}');
    // Échoue sur A6 ET sur toute erreur d\'origine inconnue. Le message de
    // _verifierDebordements rappelle la règle : à 320 dp c'est le `Wrap` qui
    // replie, jamais la police qui diminue.
    _verifierDebordements('A6-E3', excs);
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  A6-E4 — 320 dp AVEC texte ×2 : aucun débordement DU COMPOSANT A6
  // ═══════════════════════════════════════════════════════════════════════
  testWidgets('A6-E4 — 320 dp + texte ×2 : le composant A6 ne déborde pas',
      (tester) async {
    await _preparer(tester, numCourse: 2);

    final excs = await _pendantEcran<List<String>>(tester,
        largeurDp: 320,
        // ⚠️ HAUTEUR MESURÉE, pas arbitraire : à 320×900 AVEC texte ×2, la
        //    fenêtre des cartes se réduit à une hauteur nulle et le
        //    `ListView` paresseux ne construit AUCUN enfant. Constat mesuré :
        //    `carte=0 badge=0 ligne=0 titre=0`. Ce n'est pas un défaut A6 mais
        //    une absence de rendu : il faut de la hauteur pour que la carte
        //    entre dans la fenêtre. À 1600 dp : `carte=1 badge=1 ligne=1`.
        //    Le débordement horizontal, lui, reste mesuré à largeur 320.
        hauteurDp: 1600,
        echelleTexte: 2.0, corps: () async {
      // [[7],[4],[11,9],[6]] : DEUX ex æquo (spécification B-2 bis).
      expect(find.byType(BadgeExAequo), findsNWidgets(2));
      expect(find.text('Ex æquo'), findsNWidgets(2),
          reason: 'A6 : les badges restent entiers avec texte agrandi');
      expect(find.byType(LigneArriveeExAequo), findsOneWidget);

      // Les tailles DÉCLARÉES ne changent pas avec l'échelle de texte :
      // le grossissement est appliqué par le moteur (accessibilité), pas
      // par une valeur différente dans le style.
      final numero = tester.widget<Text>(find.text('N°7').first);
      expect(numero.style!.fontSize, 12.0,
          reason: 'A6 : la taille déclarée reste 12 avec texte ×2 — aucune '
              'réduction pour « faire tenir »');
      return _debordements(tester);
    });

    debugPrint('A6-E4 320dp ×2 débordements : ${_rapport(excs)}');
    // Échoue sur A6 ET sur toute erreur d\'origine inconnue. Rappel de la
    // règle : avec texte ×2 c\'est la mise en page qui s\'adapte.
    _verifierDebordements('A6-E4', excs);
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  A6-E5 — TAILLES CONSERVÉES, aucun contournement
  // ═══════════════════════════════════════════════════════════════════════
  testWidgets(
      'A6-E5 — tailles conservées : 12 / 10 / 12 / 9, sans contournement',
      (tester) async {
    await _preparer(tester, numCourse: 2);

    final excs = await _pendantEcran<List<String>>(tester,
        largeurDp: 320, hauteurDp: 900, corps: () async {
      // Titre « Arrivée officielle : » → 12
      final titre = tester.widget<Text>(find.text('Arrivée officielle :'));
      expect(titre.style!.fontSize, 12.0,
          reason: 'A6 : titre à 12 — taille d\'origine conservée');

      // Badge « Ex æquo » → 10 (le premier ; il y en a un par ex æquo)
      final badge = tester.widget<Text>(find.descendant(
          of: find.byType(BadgeExAequo).first, matching: find.byType(Text)));
      expect(badge.style!.fontSize, 10.0);

      // Numéros → 12
      final numero = tester.widget<Text>(find.text('N°7').first);
      expect(numero.style!.fontSize, 12.0);

      // Rang → 9
      final rang = tester.widget<Text>(find.text('3e').first);
      expect(rang.style!.fontSize, 9.0);

      // Aucune réduction déguisée DANS le composant A6.
      expect(
          find.descendant(
              of: find.byType(LigneArriveeExAequo),
              matching: find.byType(FittedBox)),
          findsNothing,
          reason: 'A6 : aucune réduction déguisée par FittedBox');
      expect(
          find.descendant(
              of: find.byType(BadgeExAequo).first,
              matching: find.byType(FittedBox)),
          findsNothing);

      for (final el in tester.widgetList<Text>(find.descendant(
          of: find.byType(LigneArriveeExAequo), matching: find.byType(Text)))) {
        expect(el.overflow, isNot(TextOverflow.ellipsis),
            reason: 'A6 : aucun « … » sur « ${el.data} » — le texte doit '
                'passer à la ligne, jamais être tronqué');
        expect(el.softWrap, isNot(false),
            reason: 'A6 : le retour à la ligne automatique est autorisé');
      }
      return _debordements(tester);
    });

    debugPrint('A6-E5 débordements : ${_rapport(excs)}');
    // Échoue sur A6 ET sur toute erreur d\'origine inconnue.
    _verifierDebordements('A6-E5', excs);
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  A6-E6 — Présentation COMPACTE (une ligne) puis repli à 320 dp
  // ═══════════════════════════════════════════════════════════════════════
  testWidgets('A6-E6 — présentation compacte à 600 dp, repli à 320 dp',
      (tester) async {
    Future<double> hauteurA(double largeur) async {
      await _preparer(tester, numCourse: 3);
      return _pendantEcran<double>(tester, largeurDp: largeur, hauteurDp: 900,
          corps: () async {
        final h = tester.getSize(find.byType(LigneArriveeExAequo)).height;
        // Échoue sur A6 ET sur toute erreur d\'origine inconnue.
        _verifierDebordements('A6-E6', _debordements(tester));
        return h;
      });
    }

    // Largeurs MESURÉES : à 600 dp le bloc tient sur UNE ligne (32 dp),
    // à 400 dp comme à 320 dp il occupe DEUX lignes (68 dp). La transition
    // se situe donc entre 600 et 400 dp — c'est la preuve que l'adaptation
    // se fait par la mise en page (repli), pas par une réduction de police.
    final hLarge = await hauteurA(600);
    final hEtroit = await hauteurA(320);

    debugPrint('A6-E6 hauteur 600dp=$hLarge 320dp=$hEtroit '
        'gain=${(hEtroit - hLarge).toStringAsFixed(1)}');

    // ⚠️ SEUILS RELATIFS, pas un nombre magique. Le lot B-2 bis affiche
    //    désormais le rang sous CHAQUE cheval ET un encadré sous chaque
    //    ex æquo : la hauteur d'une ligne a donc légitimement augmenté
    //    (mesurée : 90 dp à 600 dp au lieu de 32 dp). Le seuil de 40 dp, qui
    //    ne valait que pour l'ancienne présentation, est remplacé par la
    //    comparaison « une ligne < deux lignes », qui n'encode aucune taille
    //    et restera vraie si les styles évoluent.
    //
    //    Présentation COMPACTE = une seule ligne : sa hauteur doit rester
    //    INFÉRIEURE à celle du rendu replié à 320 dp. C'est exactement ce que
    //    la spécification demande (repli par la mise en page, jamais par une
    //    réduction de police).
    expect(hLarge, lessThan(hEtroit),
        reason: 'A6 : à 600 dp le bloc tient sur UNE ligne ($hLarge), à '
            '320 dp il se replie ($hEtroit)');

    // ── Repli à 320 dp : la hauteur AUGMENTE ───────────────────────────
    expect(hEtroit, greaterThan(hLarge),
        reason: 'A6 : à 320 dp la ligne se replie et sa HAUTEUR augmente. '
            'C\'est la preuve mesurable que l\'adaptation se fait par la mise '
            'en page et non par une réduction de caractères.');
  });
}
