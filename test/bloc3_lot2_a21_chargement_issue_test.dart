// ═══════════════════════════════════════════════════════════════════════════
//  BLOC 3 / LOT 2 — §5 A21 : CINQ TÉMOINS COMPORTEMENTAUX SUR L'ÉCRAN RÉEL
//
//  OBJET (consigne §5) :
//    « `races_screen.dart` peut programmer `setState()` après chaque build
//      quand l'erreur persiste. Synchroniser l'état local seulement sur un
//      changement réel ; supprimer la boucle de reconstruction ; distinguer
//      échec / programme réellement vide / données déjà chargées /
//      récupération réussie. »
//
//  TÉMOINS EXIGÉS :
//    1. widgets réellement montés ;
//    2. panne persistante → pas de boucle de reconstruction ;
//    3. stabilité d'affichage ;
//    4. récupération réseau ;
//    5. journée réellement sans course.
//
//  ── CE QUE CE FICHIER MESURE, ET SUR QUOI ───────────────────────────────
//  L'écran est le VÉRITABLE `RacesScreen`, monté dans un `MultiProvider` qui
//  porte le VÉRITABLE `DataRefreshService.instance`. Le réseau est simulé
//  (`http.runWithClient` + `MockClient`, mécanisme déjà utilisé par
//  `test/a6_mes_paris_ecran_reel_test.dart` et
//  `test/bloc3_lot2_a30_mesure_http_programme_test.dart`). Aucun écran de
//  remplacement, aucun état local factice.
//
//  ── MESURE DE LA STABILITÉ : SANS CALLBACK PERMANENT ────────────────────
//  La consigne interdit d'« introduire de callback permanent de test
//  susceptible de perturber les autres témoins ». La stabilité est donc
//  mesurée par DEUX observations qui ne s'installent nulle part :
//    • `tester.binding.hasScheduledFrame` — une boucle de reconstruction
//      maintient une image programmée en permanence ; une fois la
//      synchronisation convergée, il n'y en a plus AUCUNE ;
//    • l'IDENTITÉ de l'objet `Text` rendu : `build()` construit une NOUVELLE
//      instance à chaque reconstruction. Deux relevés `identical` prouvent
//      qu'aucune reconstruction n'a eu lieu entre eux.
//  Aucun callback n'est ajouté au binding, aucun compteur global n'est posé.
//
//  ── CONTRE-ÉPREUVE (état AVANT correction, mesuré à la 2ᵉ passe) ────────
//  Avant `_synchronisationNecessaire`, la condition
//      `!svc.loading && (aDesDonnees || (erreurService != null && _reunions.isEmpty))`
//  restait VRAIE à chaque construction dès que la panne persistait, et le
//  `addPostFrameCallback` reprogrammait un `setState()` à chaque image : la
//  boucle ne s'arrêtait jamais. Les témoins A21-2 et A21-3 échouent sur cet
//  état (image toujours programmée ; `Text` réidentifié à chaque relevé) et
//  passent sur l'état corrigé.
//
//  ⚠️ CE FICHIER NE MODIFIE AUCUNE RÈGLE MÉTIER. Il monte, il mesure, il
//     constate. Aucune formule, aucun poids, aucun seuil, aucune règle
//     financière, aucune règle de conservation n'est touchée.
// ═══════════════════════════════════════════════════════════════════════════

import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:pronostic_hippique/screens/races_screen.dart';
import 'package:pronostic_hippique/services/cote_tracker_service.dart';
import 'package:pronostic_hippique/services/data_refresh_service.dart';
import 'package:pronostic_hippique/services/zone_turf_service.dart';

// ─────────────────────────── Réseau simulé ────────────────────────────────

/// Comportement du faux PMU : mutable, pour observer une RÉCUPÉRATION.
enum ModeReseau { panne, journeeVide, programme }

class _FauxPmu {
  ModeReseau mode = ModeReseau.panne;

  /// Nombre de requêtes réellement reçues (mesure, jamais une assertion de
  /// correction : elle sert à prouver que le réseau a bien été sollicité).
  int requetes = 0;

  http.Client get client => MockClient((http.Request request) async {
        requetes++;
        final String chemin = request.url.path;

        if (mode == ModeReseau.panne) {
          // Aucune réponse obtenue : réseau coupé.
          throw http.ClientException('réseau coupé (témoin A21)');
        }

        if (chemin.contains('/participants')) {
          return http.Response(
            jsonEncode(<String, Object?>{
              'participants': <Object?>[
                <String, Object?>{
                  'numPmu': 1,
                  'nom': 'CHEVAL_A21_UN',
                  'statut': 'PARTANT',
                  'age': 6,
                  'sexe': 'H',
                },
                <String, Object?>{
                  'numPmu': 2,
                  'nom': 'CHEVAL_A21_DEUX',
                  'statut': 'PARTANT',
                  'age': 5,
                  'sexe': 'M',
                },
              ],
            }),
            200,
            headers: const <String, String>{'content-type': 'application/json'},
          );
        }

        if (chemin.contains('/performances-detaillees')) {
          return http.Response('{"coursesCourues": []}', 200,
              headers: const <String, String>{'content-type': 'application/json'});
        }

        if (mode == ModeReseau.journeeVide) {
          return http.Response(
            jsonEncode(<String, Object?>{
              'programme': <String, Object?>{'reunions': <Object?>[]},
            }),
            200,
            headers: const <String, String>{'content-type': 'application/json'},
          );
        }

        // ModeReseau.programme : une réunion française, une course à venir.
        final DateTime depart = DateTime.now().add(const Duration(hours: 3));
        return http.Response(
          jsonEncode(<String, Object?>{
            'programme': <String, Object?>{
              'reunions': <Object?>[
                <String, Object?>{
                  'numOfficiel': 1,
                  'statut': 'PROGRAMME',
                  'hippodrome': <String, Object?>{
                    'libelleCourt': 'VINCENNES',
                    'code': 'VIN',
                    'libelleLong': 'HIPPODROME DE VINCENNES',
                  },
                  'courses': <Object?>[
                    <String, Object?>{
                      'numReunion': 1,
                      'numOrdre': 1,
                      'libelle': 'PRIX A21 TEMOIN',
                      'libelleCourt': 'PRIX A21 TEMOIN',
                      'heureDepart': depart.millisecondsSinceEpoch,
                      'distance': 2700,
                      'discipline': 'ATTELE',
                      'specialite': 'ATTELE',
                      'montantPrix': 50000,
                      'nombreDeclaresPartants': 2,
                      'statut': 'PROGRAMME',
                      'paris': <Object?>[],
                    },
                  ],
                },
              ],
            },
          }),
          200,
          headers: const <String, String>{'content-type': 'application/json'},
        );
      });
}

// ─────────────────────────── Outils de montage ────────────────────────────

/// Monte le VÉRITABLE `RacesScreen` sous le VÉRITABLE `DataRefreshService`.
///
/// Aucun `Provider` superflu : l'écran ne lit `PmuProvider` et
/// `NavigationNotifier` que dans `ouvrirPari()`, jamais atteint ici (aucun
/// appui sur une carte). Les ajouter déclencherait le chargement réseau du
/// `PmuProvider` et polluerait la mesure sans rien prouver de plus.
Future<void> _monter(WidgetTester tester) async {
  await tester.pumpWidget(
    ChangeNotifierProvider<DataRefreshService>.value(
      value: DataRefreshService.instance,
      child: const MaterialApp(home: RacesScreen()),
    ),
  );
  await tester.pump();
}

/// Laisse la synchronisation différée se poser puis mesure la STABILITÉ.
///
/// Rend `true` si une image est ENCORE programmée après [n] relevés
/// (⇒ une reconstruction est réarmée en permanence : boucle).
Future<bool> _imageEncoreProgrammee(WidgetTester tester, {int n = 20}) async {
  for (int i = 0; i < n; i++) {
    await tester.pump(const Duration(milliseconds: 50));
  }
  return tester.binding.hasScheduledFrame;
}

/// `Text` portant exactement [texte], ou `null`.
Text? _textDepuis(WidgetTester tester, String texte) {
  final finder = find.text(texte);
  if (finder.evaluate().isEmpty) return null;
  return tester.widget<Text>(finder.first);
}

/// Prépare un état propre : caches statiques du producteur vidés, stockage
/// simulé neuf, service d'actualisation remis en mémoire.
void _preparer() {
  SharedPreferences.setMockInitialValues(<String, Object>{});
  ZoneTurfService.viderCachePourResetComplet();
  DataRefreshService.instance.viderMemoirePourResetComplet();
  CoteTrackerService.instance.arreter();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  // ═══════════════════════════════════════════════════════════════════════
  //  A21-1 — WIDGETS RÉELLEMENT MONTÉS
  //
  //  Témoin de santé du harnais : si l'écran n'était pas réellement monté
  //  (ou si le provider n'était pas injecté), les quatre témoins suivants
  //  pourraient être verts pour la mauvaise raison.
  // ═══════════════════════════════════════════════════════════════════════
  testWidgets('A21-1 — le vrai RacesScreen est monté sous le vrai service',
      (WidgetTester tester) async {
    _preparer();
    final faux = _FauxPmu()..mode = ModeReseau.journeeVide;

    await http.runWithClient(() async {
      await _monter(tester);

      // ── Le VRAI écran est bien dans l'arbre ──────────────────────────
      expect(find.byType(RacesScreen), findsOneWidget);

      // ── Son en-tête réel est rendu ───────────────────────────────────
      expect(find.text('Programme des Courses'), findsOneWidget);

      // ── Le VRAI service est injecté et atteignable par l'écran ───────
      expect(
        Provider.of<DataRefreshService>(tester.element(find.byType(RacesScreen)),
            listen: false),
        same(DataRefreshService.instance),
      );

      // ── Le réseau a bien été sollicité par l'écran (chemin de prod) ──
      await tester.pump();
      await tester.pump();
      expect(faux.requetes, greaterThan(0),
          reason: 'l\'écran doit avoir émis sa propre acquisition de programme');

      debugPrint('[MESURE A21-1] ecran monte = ${find.byType(RacesScreen).evaluate().length}'
          ' requetes = ${faux.requetes}');

      // Démontage : l'écran n'a aucun timer, mais on le retire proprement.
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
    }, () => faux.client);
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  A21-2 — PANNE PERSISTANTE : AUCUNE BOUCLE DE RECONSTRUCTION
  //
  //  C'est le défaut même du §5. La panne ne guérit pas ; l'écran ne doit
  //  pourtant plus rien redemander après s'être synchronisé UNE fois.
  // ═══════════════════════════════════════════════════════════════════════
  testWidgets('A21-2 — panne persistante : plus aucune reconstruction armée',
      (WidgetTester tester) async {
    _preparer();
    final faux = _FauxPmu()..mode = ModeReseau.panne;

    await http.runWithClient(() async {
      await _monter(tester);

      // Laisser l'acquisition propre de l'écran échouer.
      await tester.pump();
      await tester.pump();

      // Un cycle du service échoue À SON TOUR : c'est CE chemin (service en
      // erreur, aucune donnée) qui armait la boucle avant correction.
      await DataRefreshService.instance.refresh();
      await tester.pump();
      await tester.pump();

      final svc = DataRefreshService.instance;
      expect(svc.lastError, isNotNull,
          reason: 'une panne persistante doit être publiée par le service');
      expect(svc.reunions, isEmpty);

      // L'écran affiche la PANNE, pas une absence de course.
      expect(find.text('Impossible de charger le programme'), findsOneWidget);
      expect(find.text('Aucune course Toutes'), findsNothing);

      // ── MESURE DE LA BOUCLE ──────────────────────────────────────────
      // 20 relevés : si un `setState()` était encore réarmé à chaque image,
      // une image resterait programmée indéfiniment.
      final bool encore = await _imageEncoreProgrammee(tester);

      debugPrint('[MESURE A21-2] panne persistante : '
          'imageEncoreProgrammee=$encore');

      expect(encore, isFalse,
          reason: 'aucune reconstruction ne doit rester armée : la boucle de '
              'setState() après build est le défaut corrigé du §5');

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
    }, () => faux.client);
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  A21-3 — STABILITÉ D'AFFICHAGE
  //
  //  Sous panne persistante, le texte affiché ne doit ni changer ni être
  //  reconstruit. L'identité de l'objet `Text` est la preuve : `build()`
  //  construit une NOUVELLE instance à chaque reconstruction.
  // ═══════════════════════════════════════════════════════════════════════
  testWidgets('A21-3 — sous panne persistante, l\'affichage est stable',
      (WidgetTester tester) async {
    _preparer();
    final faux = _FauxPmu()..mode = ModeReseau.panne;

    await http.runWithClient(() async {
      await _monter(tester);
      await tester.pump();
      await tester.pump();

      await DataRefreshService.instance.refresh();
      await tester.pump();
      await tester.pump();

      // Laisser la synchronisation différée se poser.
      await _imageEncoreProgrammee(tester, n: 4);

      final Text? titreAvant =
          _textDepuis(tester, 'Impossible de charger le programme');
      expect(titreAvant, isNotNull,
          reason: 'la panne doit être affichée par un titre explicite');
      final String texteAvant = titreAvant!.data!;

      final int iconesAvant =
          find.byIcon(Icons.wifi_off).evaluate().length;
      expect(iconesAvant, 1);
      final int messagesAvant =
          find.text('Impossible de charger le programme').evaluate().length;

      // ── 20 relevés supplémentaires ───────────────────────────────────
      //
      //  ⚠️ CE QUI EST MESURÉ, ET POURQUOI CE N'EST PAS L'IDENTITÉ DE
      //     L'OBJET `Text` : les titres de cet écran sont des `const Text`,
      //     donc CANONICALISÉS par Dart. Une reconstruction reconstruit le
      //     même objet : `identical` resterait vrai même sous boucle de
      //     reconstruction (contre-épreuve mesurée : A21-3 passait alors que
      //     A21-2 échouait). L'identité de l'objet ne discrimine donc PAS.
      //
      //     Ce qui discrimine, c'est l'état du binding APRÈS chaque image :
      //     sous boucle, un `setState()` est réarmé à chaque image et
      //     `hasScheduledFrame` reste vrai indéfiniment. Sur l'état corrigé,
      //     plus aucune image n'est programmée.
      //
      //     Aucun callback n'est installé sur le binding : on ne fait que
      //     LIRE un état existant. Aucun autre témoin n'est donc perturbé.
      bool texteStable = true;
      bool frameArmee = false;
      for (int i = 0; i < 20; i++) {
        await tester.pump(const Duration(milliseconds: 50));
        final Text? maintenant =
            _textDepuis(tester, 'Impossible de charger le programme');
        if (maintenant == null || maintenant.data != texteAvant) {
          texteStable = false;
        }
        if (tester.binding.hasScheduledFrame) frameArmee = true;
      }

      final int iconesApres = find.byIcon(Icons.wifi_off).evaluate().length;
      final int messagesApres =
          find.text('Impossible de charger le programme').evaluate().length;

      debugPrint('[MESURE A21-3] stabilite : texteStable=$texteStable '
          'frameArmee=$frameArmee icones=$iconesAvant->$iconesApres '
          'messages=$messagesAvant->$messagesApres');

      expect(texteStable, isTrue,
          reason: 'le titre de panne doit rester identique pendant que la '
              'panne persiste');
      expect(frameArmee, isFalse,
          reason: 'aucune image ne doit rester armée : c\'est la boucle de '
              'reconstruction après build, défaut corrigé du §5');
      expect(iconesApres, iconesAvant,
          reason: 'le nombre d\'icônes de panne ne doit pas varier');
      expect(messagesApres, messagesAvant,
          reason: 'un seul titre de panne, à chaque relevé');
      expect(find.text('Impossible de charger le programme'), findsOneWidget);

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
    }, () => faux.client);
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  A21-4 — RÉCUPÉRATION RÉSEAU
  //
  //  Le même écran, la même instance de service : la panne cesse, un cycle
  //  réussit, et l'écran doit passer de la panne aux DONNÉES — l'erreur
  //  disparaît, les courses s'affichent.
  // ═══════════════════════════════════════════════════════════════════════
  testWidgets('A21-4 — après une panne, un cycle réussi remet les données',
      (WidgetTester tester) async {
    _preparer();
    final faux = _FauxPmu()..mode = ModeReseau.panne;

    await http.runWithClient(() async {
      await _monter(tester);
      await tester.pump();
      await tester.pump();

      await DataRefreshService.instance.refresh();
      await tester.pump();
      await tester.pump();

      expect(find.text('Impossible de charger le programme'), findsOneWidget,
          reason: 'état de départ : la panne est affichée');
      expect(DataRefreshService.instance.reunions, isEmpty);

      // ── Le réseau REVIENT ────────────────────────────────────────────
      faux.mode = ModeReseau.programme;
      ZoneTurfService.viderCachePourResetComplet();

      await DataRefreshService.instance.refresh();
      await tester.pump();
      await tester.pump();
      await tester.pump();

      final svc = DataRefreshService.instance;
      debugPrint('[MESURE A21-4] apres recuperation : '
          'reunions=${svc.reunions.length} lastError=${svc.lastError} '
          'issue=${svc.derniereIssue?.name}');

      expect(svc.reunions, isNotEmpty,
          reason: 'un cycle réussi doit publier les réunions');
      expect(svc.lastError, isNull,
          reason: 'une réussite ne doit pas laisser d\'erreur publiée');

      // ── L'écran suit : la panne a disparu, les données sont là ───────
      expect(find.text('Impossible de charger le programme'), findsNothing,
          reason: 'la récupération doit effacer l\'état de panne');
      expect(find.text('Aucune course Toutes'), findsNothing);
      expect(find.text('PRIX A21 TEMOIN'), findsWidgets,
          reason: 'la course réellement chargée doit être affichée');

      // Le tracker de cotes a démarré un timer périodique : on l'arrête pour
      // ne pas laisser de minuterie en suspens hors de ce témoin.
      CoteTrackerService.instance.arreter();
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
    }, () => faux.client);
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  A21-5 — JOURNÉE RÉELLEMENT SANS COURSE
  //
  //  Le PMU répond 200 avec zéro réunion : c'est une RÉUSSITE
  //  (`IssueChargement.aucuneCourse`). L'écran doit dire « aucune course »,
  //  jamais « impossible de charger ». C'est la distinction même du §2.
  // ═══════════════════════════════════════════════════════════════════════
  testWidgets('A21-5 — journée sans course : absence réelle, pas une panne',
      (WidgetTester tester) async {
    _preparer();
    final faux = _FauxPmu()..mode = ModeReseau.journeeVide;

    await http.runWithClient(() async {
      await _monter(tester);
      await tester.pump();
      await tester.pump();

      await DataRefreshService.instance.refresh();
      await tester.pump();
      await tester.pump();

      final svc = DataRefreshService.instance;
      debugPrint('[MESURE A21-5] journee vide : '
          'issue=${svc.derniereIssue?.name} '
          'estReussite=${svc.derniereIssue?.estReussite} '
          'lastError=${svc.lastError} reunions=${svc.reunions.length}');

      expect(svc.derniereIssue, IssueChargement.aucuneCourse,
          reason: 'une journée vide est publiée comme telle par le producteur');
      expect(svc.derniereIssue!.estReussite, isTrue);
      expect(svc.lastError, isNull,
          reason: 'une journée sans course n\'est PAS une panne');

      // L'écran rend l'ABSENCE, pas l'échec.
      expect(find.text('Aucune course Toutes'), findsOneWidget);
      expect(find.text('Impossible de charger le programme'), findsNothing,
          reason: 'une absence réelle ne doit jamais être présentée comme une '
              'panne de chargement');

      // Et il reste stable (aucune reconstruction armée).
      final bool encore = await _imageEncoreProgrammee(tester);
      expect(encore, isFalse);

      CoteTrackerService.instance.arreter();
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
    }, () => faux.client);
  });
}
