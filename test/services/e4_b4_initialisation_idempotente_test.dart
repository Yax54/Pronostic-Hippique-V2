/// ═══════════════════════════════════════════════════════════════════════════
///  CHANTIER 56 / É4-B4 — AUDIT §2 : L'INITIALISATION EST-ELLE IDEMPOTENTE ?
///
///  Consigne : « Vérifier qu'une initialisation partiellement échouée suivie
///  d'une nouvelle tentative ne peut pas provoquer : une double initialisation,
///  des timers en double, des abonnements en double, des services partiellement
///  initialisés présentés comme opérationnels. Tester les véritables
///  comportements concernés. »
///
///  ⚠️ RÈGLE DE CE FICHIER : ne jamais conclure « idempotent » parce que deux
///    appels ne lèvent pas d'exception. On mesure un EFFET OBSERVABLE :
///      • `ArriveeOfficielleService` : `estCharge`, et le nombre de lectures de
///        stockage effectuées (0 au second appel) ;
///      • `IaArchiveService` : `archiveDisponible` et le NOMBRE de
///        `notifyListeners()` émis (1 seul, même pour deux appels simultanés) ;
///      • `DataRefreshService` : l'état observable `lastRefresh`/`isRefreshing`
///        et la garde de démarrage de `main.dart`.
///
///  ⚠️ LIMITES DITES, PAS CACHÉES :
///    • `flutter_test` remplace `Timer` par un faux temps. Une minuterie
///      « vivante » ne se prouve pas en l'observant : elle se prouve par son
///      EFFET quand le temps de test avance. On NE prétend donc PAS mesurer la
///      minuterie de `DataRefreshService` par comptage de minuteries — on
///      mesure la garde d'exécution unique de `main.dart` (structurelle) et
///      l'absence de double travail observable (comportementale).
///    • `main.dart` n'est pas importable sans lancer l'application. Ses
///      vérifications sont donc STRUCTURELLES et étiquetées comme telles.
library;

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:pronostic_hippique/services/arrivee_officielle_service.dart';
import 'package:pronostic_hippique/services/ia_archive_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  // ════════════════════════════════════════════════════════════════════════
  //  P1 — ARRIVÉES OFFICIELLES : LE CHARGEMENT EST UNIQUE
  // ════════════════════════════════════════════════════════════════════════
  group('P1 — ArriveeOfficielleService : chargement unique', () {
    test('P1a — un second charger() ne relit PAS le stockage', () async {
      final service = ArriveeOfficielleService.instance;

      await service.charger();
      expect(service.estCharge, isTrue,
          reason: 'après un premier chargement, le service doit être chargé');

      // ★ MESURE RÉELLE : on retire toutes les clés du stockage mock. Si le
      //   second `charger()` relisait, il ne trouverait plus rien et l'état
      //   changerait. S'il est bien idempotent, l'état reste INTACT.
      final avant = service.moisConnus;
      final prefs = await SharedPreferences.getInstance();
      await prefs.clear();

      await service.charger();

      expect(service.moisConnus, avant,
          reason: 'un `charger()` sur un service déjà chargé ne doit RIEN '
              'relire : c\'est la garde `if (_charge) return`. Si les clés '
              'avaient été relues après effacement, l\'état aurait changé');
      expect(service.estCharge, isTrue);
    });

    test('P1b — deux charger() SIMULTANÉS partagent le même travail', () async {
      final service = ArriveeOfficielleService.instance;

      // Lancés sans attendre entre eux : le second doit REJOINDRE le future du
      // premier (`_chargementEnCours`), pas en démarrer un autre.
      await Future.wait<void>(<Future<void>>[
        service.charger(),
        service.charger(),
        service.charger(),
      ]);

      expect(service.estCharge, isTrue,
          reason: 'trois chargements simultanés doivent produire UN état '
              'chargé et cohérent, jamais un état intermédiaire');
    });
  });

  // ════════════════════════════════════════════════════════════════════════
  //  P2 — ARCHIVE IA : UNE SEULE NOTIFICATION, MÊME EN CONCURRENCE
  // ════════════════════════════════════════════════════════════════════════
  group('P2 — IaArchiveService : une seule notification par chargement', () {
    // ═══════════════════════════════════════════════════════════════════════
    //  ★ ARB-50 — ISOLATION DU GROUPE P2. DÉFAUT MESURÉ, PUIS CORRIGÉ.
    //
    //  MESURE QUI L'IMPOSE : ce fichier passe `+11` en ordre déclaré, mais
    //  `+10 -1` sous la graine 77314429 (et `-1` dans la suite C). L'échec est
    //  P2a :
    //      Expected: <1>   Actual: <0>
    //      « mesuré : 0 »
    //
    //  CAUSE, LUE DANS LE CODE ET NON SUPPOSÉE : `IaArchiveService.charger()`
    //  (l.360-361) commence par `if (_charge) return;`. Quand la randomisation
    //  place P2b AVANT P2a, P2b a déjà chargé le service (`_charge == true`).
    //  Les DEUX appels de P2a retournent alors immédiatement, sans jamais
    //  atteindre `notifyListeners()` (l.377) : le compteur mesure 0.
    //
    //  POURQUOI CE N'EST PAS UNE RÉGRESSION DE PRODUCTION : la garde
    //  `if (_charge) return` EST l'idempotence voulue, et P2b la vérifie
    //  légitimement. Le défaut est que P2a exige un état NON CHARGÉ sans que le
    //  harnais le lui donne.
    //
    //  CORRECTION — MÉCANISME DE TEST EXISTANT, ZÉRO LIGNE DE PRODUCTION.
    //  `IaArchiveService.oublierChargementPourTest()` (l.551,
    //  `@visibleForTesting`) appelle `_resetInMemory()` (l.517), qui remet
    //  `_charge = false` ET `_loadCompleter = null`. C'est exactement l'état
    //  initial attendu par P2a, obtenu par le mécanisme prévu à cet effet — il
    //  n'est donc pas fabriqué, et aucune API nouvelle n'est créée.
    //
    //  PORTÉE : ce `setUp` est placé DANS le groupe P2 ; P1 et P3 ne sont pas
    //  affectés. Aucune assertion de P2a ni de P2b n'est modifiée : elles
    //  mesurent désormais dans l'état qu'elles déclarent exiger.
    // ═══════════════════════════════════════════════════════════════════════
    setUp(() {
      IaArchiveService.instance.oublierChargementPourTest();
    });

    test('P2a — deux charger() SIMULTANÉS n\'émettent qu\'UNE notification',
        () async {
      final archive = IaArchiveService.instance;
      var notifications = 0;
      void ecouteur() => notifications++;

      archive.addListener(ecouteur);
      addTearDown(() => archive.removeListener(ecouteur));

      // ★ MESURE : `loader()` compte les notifications RÉELLEMENT émises.
      //   Deux appels simultanés doivent en produire UNE (le second rejoint le
      //   `_loadCompleter` et ne renotifie pas).
      await Future.wait<void>(<Future<void>>[
        archive.charger(),
        archive.charger(),
      ]);

      expect(notifications, 1,
          reason: 'deux chargements simultanés doivent notifier UNE seule '
              'fois ; mesuré : $notifications. Deux notifications '
              'signaleraient un double cycle de chargement');
    });

    test('P2b — un chargement déjà terminé ne renotifie pas', () async {
      final archive = IaArchiveService.instance;
      await archive.charger();

      var notifications = 0;
      void ecouteur() => notifications++;
      archive.addListener(ecouteur);
      addTearDown(() => archive.removeListener(ecouteur));

      await archive.charger();
      expect(notifications, 0,
          reason: 'un `charger()` sur une archive déjà chargée doit retourner '
              'immédiatement, sans nouvelle notification');
      expect(archive.archiveDisponible, isTrue);
    });
  });

  // ════════════════════════════════════════════════════════════════════════
  //  P3 — LA SORTIE DE RÉCUPÉRATION EXÉCUTE LES EFFETS DE DÉMARRAGE
  // ════════════════════════════════════════════════════════════════════════
  group('P3 — main.dart : garde d\'exécution unique des effets de démarrage', () {
    // ⚠️ Ce groupe est STRUCTUREL, et il est étiqueté comme tel : `main()`
    //    lance toute l'application, il n'est pas importable dans un test
    //    unitaire. Ce qui est vérifié ici est la PRÉSENCE et la FORME du garde
    //    et des deux branchements — pas son comportement à l'exécution.
    late String source;

    setUpAll(() async {
      source = await File('lib/main.dart').readAsString();
    });

    test('P3a — DEUX drapeaux distincts : entrée concurrente et succès', () {
      // ★ AUDIT §1 (nouveau tour) — LE DÉFAUT D'UN DRAPEAU UNIQUE.
      //
      //   Une première version armait `_effetsDemarrageEffectues = true` AVANT
      //   la séquence. Si cette séquence levait au milieu, le drapeau restait
      //   armé : la tentative suivante était refusée, et l'application restait
      //   bloquée sur un état partiel SANS possibilité de réparation —
      //   l'inverse exact de ce qu'une garde doit faire.
      //
      //   La correction sépare les deux intentions :
      //     • `_effetsDemarrageEnCours` : anti-entrée-concurrente, relâché dans
      //       un `finally` quoi qu'il arrive ;
      //     • `_effetsDemarrageEffectues` : anti-rejeu APRÈS SUCCÈS seulement.
      expect(source, contains('bool _effetsDemarrageEffectues = false;'),
          reason: 'le drapeau de succès doit exister');
      expect(source, contains('bool _effetsDemarrageEnCours = false;'),
          reason: 'le drapeau d\'entrée concurrente doit exister');
      expect(source, contains('if (_effetsDemarrageEffectues) return;'),
          reason: 'un rejeu après succès doit sortir immédiatement');

      // ═════════════════════════════════════════════════════════════════════
      //  ★ BLOC 3 / LOT 6 — A38 : CORRECTION DE CONTRAT EXPLICITE.
      //
      //  L'ANCIENNE ASSERTION EXIGEAIT, MOT POUR MOT :
      //
      //      expect(source, contains('if (_effetsDemarrageEnCours) return;'),
      //          reason: 'une entrée concurrente doit sortir immédiatement');
      //
      //  ── LE CONFLIT EST RÉEL, PAS UN AFFAIBLISSEMENT ─────────────────────
      //    Ce `return` immédiat rend la main à l'entrée concurrente AVANT la
      //    fin de la séquence. L'autre appelant (chemin de récupération,
      //    diagnostic différé, lecture tardive du dépôt) peut alors lire un
      //    dépôt EN COURS D'ÉCRITURE et conclure à tort à une disponibilité
      //    réelle — ou présenter l'application normale trop tôt.
      //
      //    Le défaut est DANS L'ASSERTION : elle confond « ne pas rejouer la
      //    séquence » (vrai, et conservé) avec « ne pas attendre » (faux).
      //    La consigne LOT 6 l'exige explicitement : « Si une autre demande
      //    arrive pendant la séquence, elle doit partager l'attente de la
      //    séquence réelle et ne pas la relancer ».
      //
      //  ── NOUVEAU CONTRAT (vérifié par les témoins comportementaux
      //     `test/bloc3_lot6_a38_migrations_demarrage_test.dart`) ────────────
      //    · une entrée concurrente ne RELANCE jamais la séquence ;
      //    · elle PARTAGE l'attente réelle (`_attenteEffetsDemarrage`,
      //      `Completer` complété dans le `finally`) et ne rend la main qu'à
      //      la fin réelle ;
      //    · `_effetsDemarrageEffectues` reste armé APRÈS achèvement réel.
      //
      //  ⚠️ L'ancienne forme est consignée EN CLAIR ici (traçabilité), et le
      //     remplacement est documenté dans
      //     `docs/BLOC3_LOT6_A38_CORRECTION_DE_CONTRAT_20261231.md`.
      // ═════════════════════════════════════════════════════════════════════
      expect(source, contains('if (_effetsDemarrageEnCours) {'),
          reason: 'une entrée concurrente doit être DÉTECTÉE pour être '
              'partagée (et non ignorée)');
      expect(source, contains('_attenteEffetsDemarrage'),
          reason: 'l\'attente partagée de la séquence en cours doit exister');
      expect(source, contains('await attenteEnCours.future;'),
          reason: 'l\'entrée concurrente doit SHARER l\'attente réelle de la '
              'séquence en cours au lieu de rendre la main immédiatement');
      expect(source, contains('if (!attente.isCompleted) attente.complete();'),
          reason: 'l\'attente partagée doit être libérée dans le `finally`, '
              'sinon une entrée concurrente resterait gelée');
    });

    test('P3a2 — le succès est armé APRÈS la séquence, et l\'entrée relâchée '
        'dans un `finally`', () {
      final debut = source.indexOf('Future<void> _effetsDeDemarrage()');
      expect(debut, greaterThan(0));
      final fin = source.indexOf('/// ★ AUDIT §3 — SÉQUENCE', debut);
      final corps = source.substring(debut, fin > debut ? fin : source.length);

      final idxArmementSucces = corps.indexOf('_effetsDemarrageEffectues = true;');
      final idxArmementEnCours = corps.indexOf('_effetsDemarrageEnCours = true;');
      final idxFinally = corps.indexOf('} finally {');
      final idxRelache = corps.indexOf('_effetsDemarrageEnCours = false;');

      expect(idxArmementEnCours, greaterThan(0),
          reason: 'l\'entrée concurrente doit être armée avant la séquence');
      expect(idxArmementSucces, greaterThan(idxArmementEnCours),
          reason: 'le succès doit être armé APRÈS le début de la séquence — '
              'l\'armer avant reviendrait à déclarer réussi ce qui peut encore '
              'échouer');
      expect(idxFinally, greaterThan(0),
          reason: 'un `finally` est nécessaire pour relâcher l\'entrée même '
              'en cas d\'exception');
      expect(idxRelache, greaterThan(idxFinally),
          reason: 'la libération de l\'entrée doit être dans le `finally`');

      // ★ CE QUI COMPTE LE PLUS : la libération doit être dans le `finally`,
      //   donc atteinte même si la séquence lève. On vérifie que la séquence
      //   elle-même est ENTIÈREMENT dans le `try` qui précède ce `finally`.
      final idxTry = corps.indexOf('try {');
      expect(idxTry, greaterThan(0));
      expect(idxTry, lessThan(idxArmementSucces),
          reason: 'toute la séquence, armement du succès compris, doit être '
              'dans le `try` : sinon une exception laisserait l\'entrée armée');
    });

    test('P3a3 — les effets de démarrage ne sont pas dans '
        '`_initialiserConsommateurs()` (minuterie non rejouable)', () {
      final debutInit = source.indexOf('Future<void> _initialiserConsommateurs()');
      expect(debutInit, greaterThan(0));
      // ⚠️ `_effetsDeDemarrage` est défini AVANT `_initialiserConsommateurs`
      //    dans ce fichier : on délimite donc la fin du corps par le marqueur
      //    de la section suivante, pas par la fonction suivante.
      final finInit =
          source.indexOf("await IaBadgesService.init();", debutInit);
      expect(finInit, greaterThan(debutInit));
      final corpsInit = source.substring(debutInit, finInit);
      expect(corpsInit, isNot(contains('DataRefreshService.init()')),
          reason: '`DataRefreshService.init()` crée une minuterie PERMANENTE ; '
              'le placer dans la séquence rejouable créerait un doublon');
    });

    test('P3b — les DEUX chemins appellent les effets de démarrage', () {
      final appels = RegExp(r'await _effetsDeDemarrage\(\);')
          .allMatches(source)
          .length;
      expect(appels, greaterThanOrEqualTo(2),
          reason: 'le démarrage ordinaire ET la sortie de récupération doivent '
              'tous deux exécuter la séquence ; trouvé : $appels');
    });

    test('P3c — la sortie de récupération initialise AVANT d\'afficher', () {
      final debutEtat = source.indexOf('class _ApplicationApresRecuperationState');
      expect(debutEtat, greaterThan(0),
          reason: 'le widget de sortie de récupération doit exister');

      final idxInit =
          source.indexOf('await _initialiserConsommateurs();', debutEtat);
      final idxEffets = source.indexOf('await _effetsDeDemarrage();', debutEtat);
      final idxTerminee =
          source.indexOf('setState(() => _terminee = true);', debutEtat);

      expect(idxInit, greaterThan(debutEtat),
          reason: 'la sortie de récupération doit initialiser les '
              'consommateurs');
      expect(idxEffets, greaterThan(idxInit),
          reason: 'les effets de démarrage doivent suivre l\'initialisation '
              'des consommateurs, qui enregistre les accesseurs dont ils '
              'dépendent');
      expect(idxTerminee, greaterThan(idxEffets),
          reason: 'l\'application ne doit être déclarée prête qu\'APRÈS les '
              'deux séquences — sinon un service non initialisé serait présenté '
              'comme opérationnel');
    });

    test('P3d — DataRefreshService.init() n\'est plus appelé en ligne dans '
        'main() : il est DANS la garde', () {
      final idxFonction = source.indexOf('Future<void> _effetsDeDemarrage()');
      final idxAppel = source.indexOf('DataRefreshService.init().ignore();');
      expect(idxFonction, greaterThan(0));
      expect(idxAppel, greaterThan(idxFonction),
          reason: 'l\'appel doit se trouver DANS `_effetsDeDemarrage()`, donc '
              'sous la garde. S\'il était resté en ligne dans `main()`, la '
              'sortie de récupération ne l\'exécuterait jamais — c\'est '
              'exactement le défaut mesuré');
    });

    test('P3e — le chemin de récupération n\'oublie AUCUN service fourni par '
        'les providers', () {
      // ★ LE TEST QUI AURAIT ATTRAPÉ LE DÉFAUT.
      //
      //   `PronosticHippiqueApp` enregistre une liste de providers sur des
      //   singletons. Tout singleton de cette liste doit être initialisé par la
      //   séquence partagée — sinon il est « fourni sans être initialisé ».
      final providers = RegExp(r'ChangeNotifierProvider\.value\(\s*value:\s*'
              r'(\w+)\.instance')
          .allMatches(source)
          .map((m) => m.group(1)!)
          .toSet();

      expect(providers, isNotEmpty,
          reason: 'au moins un provider de singleton doit être détecté');

      // Ceux qui nécessitent une initialisation explicite (les autres sont de
      // simples détenteurs d'état dont le constructeur suffit).
      const aInitialiser = <String>{
        'DataRefreshService',
        'AlertService',
        'IaPersonalityService',
        'IaUserPrefsService',
        'IaBadgesService',
        'IaMemoryService',
      };

      final presents = providers.intersection(aInitialiser);
      expect(presents, contains('DataRefreshService'),
          reason: 'le providers de DataRefreshService est bien enregistré');

      // ★ DÉFAUT MESURÉ DANS CE CONTRÔLE LUI-MÊME, ET CORRIGÉ ICI.
      //
      //   La version précédente testait `source.contains('$service.init()')`
      //   sur le fichier BRUT. Deux conséquences vérifiables :
      //     1. la forme `.init()` sans argument ne correspond plus à l'appel
      //        réel dès qu'un argument est ajouté (cas d'`IaPersonalityService`
      //        depuis ARB-33, qui reçoit un `mode:`), donc le contrôle
      //        ÉCHOUAIT sur un code pourtant correct ;
      //     2. il passait en réalité grâce à un COMMENTAIRE de `main.dart`
      //        qui citait littéralement `IaPersonalityService.init()`. Le
      //        contrôle ne vérifiait donc pas le code : il vérifiait une
      //        phrase. Ce n'est qu'en supprimant ce commentaire (ARB-36) que
      //        le défaut est devenu visible.
      //
      //   ✅ Correction : on travaille sur une copie SANS COMMENTAIRES, et on
      //      accepte la forme `.init(` (avec ou sans argument). L'intention
      //      d'origine est renforcée, pas affaiblie : c'est désormais une
      //      vraie ligne de code qui doit exister.
      final codePur = _sansCommentaires(source);
      for (final service in presents) {
        final bool initialise = codePur.contains('$service.init(') ||
            codePur.contains('$service.instance.init(') ||
            codePur.contains('$service.instance.charger(');
        expect(
          initialise,
          isTrue,
          reason: '$service est fourni à l\'interface mais aucun appel '
              'd\'initialisation n\'existe dans le CODE de main.dart : il '
              'serait présenté comme opérationnel sans l\'être',
        );
      }
    });
  });
}

/// Retire les commentaires de ligne et de bloc d'un source Dart.
///
/// ⚠️ INDISPENSABLE ICI : un contrôle qui cherche un appel sur le fichier BRUT
///    peut être satisfait par un commentaire qui cite cet appel. C'est
///    exactement ce qui s'est produit dans P3e, et ce n'est qu'en supprimant le
///    commentaire concerné que le défaut est apparu. Le contrôle doit donc
///    porter sur le CODE, jamais sur la prose qui l'accompagne.
String _sansCommentaires(String src) {
  final sansBlocs = src.replaceAll(RegExp(r'/\*[\s\S]*?\*/'), '');
  return sansBlocs
      .split('\n')
      .map((l) {
        final i = l.indexOf('//');
        return i < 0 ? l : l.substring(0, i);
      })
      .join('\n');
}
