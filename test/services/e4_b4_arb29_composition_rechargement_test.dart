// ═══════════════════════════════════════════════════════════════════════════
//  CHANTIER 56 / LOT 1 — ARB-29 §2
//  PREUVE DE LA COMPOSITION « viderMemoirePourResetComplet() + init() »
//  POUR IaBadgesService ET IaUserPrefsService
//
//  ⚠️ CE FICHIER PROUVE LA COMPOSITION, PAS SES DEUX MOITIÉS ISOLÉMENT.
//     Un test qui appellerait seulement `init()` prouverait une fusion ; un
//     test qui appellerait seulement `vider…()` prouverait un vidage. Les deux
//     séparés ne démontrent RIEN de la resynchronisation : c'est leur
//     enchaînement qui constitue le mécanisme autorisé par ARB-29 §1.
//
//  MESURES PRÉALABLES (ARB-28 §4) QUI FONDENT CETTE AUTORISATION :
//    · `IaBadgesService.init()` FUSIONNE (`map.forEach(... svc._debloques[id]
//      = date;)`) et ne vide jamais. MESURÉ : RAM 1 badge → état B sur disque
//      → `init()` → RAM = 2 badges (analyse_10 ET serie_3). Ce n'est PAS un
//      rechargement.
//    · `IaUserPrefsService.init()` ne réaffecte que si la clé existe
//      (`if (raw != null)`). MESURÉ : clé absente → RAM conserve
//      « Quinté+ » alors que le stockage restauré est vide. Ce n'est PAS un
//      rechargement non plus.
//    · Les deux `viderMemoirePourResetComplet()` n'écrivent RIEN sur le
//      disque. MESURÉ : `disque_inchange=true` pour les deux.
//
//  ⚠️ CE QUE CES TESTS N'ÉTABLISSENT PAS :
//    Ils ne prouvent pas le bon fonctionnement global de l'application, ni
//    qu'aucun autre service ne diverge. Ils prouvent les propriétés énumérées
//    par ARB-29 §2 pour ces deux services-là, et rien de plus.
// ═══════════════════════════════════════════════════════════════════════════

import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:pronostic_hippique/services/ia_badges_service.dart';
import 'package:pronostic_hippique/services/ia_user_prefs_service.dart';

// ───────────────────────────────────────────────────────────────────────────
//  États A et B pour les badges.
//  Les identifiants sont RÉELS (présents dans `IaBadgesCatalogue.tous`) :
//  un identifiant inventé serait ignoré par `tousLesBadges` et le test
//  comparerait deux ensembles vides.
// ───────────────────────────────────────────────────────────────────────────
const Map<String, String> kBadgesA = <String, String>{
  'analyse_10': '2024-01-01T10:00:00.000',
  'premier_pari': '2024-01-01T11:00:00.000',
};
const Map<String, String> kBadgesB = <String, String>{
  'serie_3': '2025-06-01T09:00:00.000',
};
/// État A' : B auquel on AJOUTE un badge déjà présent dans A. Il sert à
/// démasquer une fusion résiduelle : si la composition fusionnait au lieu de
/// remplacer, `analyse_10` (présent dans A, absent de B) survivrait.
const Map<String, String> kBadgesBsansA = <String, String>{
  'serie_3': '2025-06-01T09:00:00.000',
  'serie_5': '2025-06-02T09:00:00.000',
};

const String kCleBadges = 'ia_badges_v1';
const String kClePrefs = 'ia_user_prefs_v1';

Future<String?> _brut(String cle) async {
  final sp = await SharedPreferences.getInstance();
  return sp.getString(cle);
}

Future<void> _ecrireBadges(Map<String, String> etat) async {
  final sp = await SharedPreferences.getInstance();
  await sp.setString(kCleBadges, jsonEncode(etat));
}

Future<void> _ecrirePrefs(String typeFavori, int freq) async {
  final sp = await SharedPreferences.getInstance();
  await sp.setString(
    kClePrefs,
    jsonEncode(<String, dynamic>{
      'parType': <String, int>{typeFavori: freq},
      'hippodrome': <String, int>{},
      'mises': <double>[],
      'discipline': <String, int>{},
      'heure': <String, int>{},
    }),
  );
}

/// Les identifiants de badges RÉELLEMENT débloqués en RAM, triés.
/// C'est la donnée que l'interface affiche (`badgesDebloques`,
/// `profile_profil_tab.dart:623`), pas un compteur interne.
List<String> _idsDebloquesRam() {
  final ids = IaBadgesService.instance.tousLesBadges
      .where((b) => b.estDebloque)
      .map((b) => b.id)
      .toList()
    ..sort();
  return ids;
}

/// Les dates RÉELLEMENT portées par les badges en RAM.
Map<String, String> _datesRam() {
  final out = <String, String>{};
  for (final b in IaBadgesService.instance.tousLesBadges) {
    if (b.estDebloque) {
      out[b.id] = b.debloqueLe!.toIso8601String();
    }
  }
  return out;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final badges = IaBadgesService.instance;
  final prefsSvc = IaUserPrefsService.instance;

  // ═════════════════════════════════════════════════════════════════════════
  //  GROUPE A — IaBadgesService
  // ═════════════════════════════════════════════════════════════════════════
  group('ARB-29 A — composition vider+init sur IaBadgesService', () {
    setUp(() async {
      badges.viderMemoirePourResetComplet();
      SharedPreferences.setMockInitialValues(<String, Object>{});
      await _ecrireBadges(kBadgesA);
      await IaBadgesService.init(); // état A en RAM et sur disque
    });

    tearDown(() => badges.viderMemoirePourResetComplet());

    test('A1 — remplacement RÉEL de l\'état RAM, sans fusion', () async {
      expect(_idsDebloquesRam(), <String>['analyse_10', 'premier_pari'],
          reason: 'l\'état A doit être effectivement en RAM avant de commencer');

      // Une restauration remplace le stockage par l'état B.
      await _ecrireBadges(kBadgesB);

      // COMPOSITION AUTORISÉE PAR ARB-29 §1.
      badges.viderMemoirePourResetComplet();
      await IaBadgesService.init();

      // Preuve du REMPLACEMENT : les deux badges de A ont disparu.
      // Si `init()` seul avait été appelé, on aurait ici
      // ['analyse_10', 'premier_pari', 'serie_3'] — c'est exactement la
      // fusion mesurée en ARB-28 §4.
      expect(_idsDebloquesRam(), <String>['serie_3'],
          reason: 'la composition doit REMPLACER, pas fusionner — la présence '
              'de analyse_10 ou premier_pari révélerait une fusion');
    });

    test('A2 — rechargement EXACT des données restaurées (dates comprises)',
        () async {
      await _ecrireBadges(kBadgesB);
      badges.viderMemoirePourResetComplet();
      await IaBadgesService.init();

      // Ce n'est pas « une méthode a été appelée » qui est vérifié ici, mais
      // la DATE RÉELLEMENT PORTÉE par le badge en mémoire : c'est elle que
      // `badgesDebloques` trie et que l'interface affiche.
      expect(_datesRam(), <String, String>{
        'serie_3': '2025-06-01T09:00:00.000',
      });
    });

    test('A3 — les anciennes données disparaissent quand la clé est ABSENTE '
        'du stockage restauré', () async {
      // Cas réel : une sauvegarde ancienne ne contient pas `ia_badges_v1`.
      final sp = await SharedPreferences.getInstance();
      await sp.remove(kCleBadges);
      expect(await _brut(kCleBadges), isNull);

      badges.viderMemoirePourResetComplet();
      await IaBadgesService.init();

      // `init()` seul aurait été un NO-OP (clé absente) et aurait laissé les
      // deux badges de A en RAM. La composition doit les faire disparaître.
      expect(_idsDebloquesRam(), isEmpty,
          reason: 'aucun badge de l\'état A ne doit survivre à une '
              'restauration dont la clé est absente');
    });

    test('A4 — retour à l\'état par défaut du contrat historique quand les '
        'données sont absentes', () async {
      final sp = await SharedPreferences.getInstance();
      await sp.remove(kCleBadges);

      badges.viderMemoirePourResetComplet();
      await IaBadgesService.init();

      // Contrat historique mesuré : sans clé, le service démarre à zéro
      // débloqué, et le CATALOGUE reste intégralement disponible (les badges
      // ne disparaissent pas, ils redeviennent verrouillés).
      expect(badges.nbDebloques, 0);
      expect(badges.badgesVerrouilles.length, badges.tousLesBadges.length);
      expect(badges.tousLesBadges, isNotEmpty,
          reason: 'le catalogue ne doit jamais être vidé : seuls les '
              'déblocages sont un état persistant');
    });

    test('A5 — la composition ne modifie AUCUNE donnée persistante', () async {
      final avant = await _brut(kCleBadges);
      expect(avant, isNotNull);

      badges.viderMemoirePourResetComplet();
      await IaBadgesService.init();

      // Si `_sauvegarder()` était déclenché par la composition, la clé serait
      // réécrite — et depuis une mémoire momentanément vide, elle vaudrait
      // `{}`. C'est précisément le risque que ARB-29 §2 demande d'écarter.
      expect(await _brut(kCleBadges), avant,
          reason: 'le stockage restauré doit rester BYTE POUR BYTE identique');
    });

    test('A6 — aucune sauvegarde automatique d\'une mémoire vide', () async {
      final avant = await _brut(kCleBadges);

      // On isole la phase où la mémoire est VIDE : entre les deux appels.
      badges.viderMemoirePourResetComplet();
      expect(badges.nbDebloques, 0);
      // À cet instant précis, le disque doit encore porter l'état complet.
      expect(await _brut(kCleBadges), avant,
          reason: 'la fenêtre de mémoire vide ne doit pas être persistée');

      await IaBadgesService.init();
    });

    test('A7 — aucun reset réel : les acquis RESTAURÉS sont présents et '
        'complets', () async {
      await _ecrireBadges(kBadgesBsansA);

      badges.viderMemoirePourResetComplet();
      await IaBadgesService.init();

      // « Aucun reset réel » = on ne perd pas les acquis de l'état B.
      expect(_idsDebloquesRam(), <String>['serie_3', 'serie_5']);
      expect(badges.nbDebloques, 2,
          reason: 'les deux acquis restaurés doivent être intacts');
    });

    test('A8 — les listeners sont notifiés et les abonnements préservés',
        () async {
      var notifications = 0;
      void ecouteur() => notifications++;
      badges.addListener(ecouteur);
      addTearDown(() => badges.removeListener(ecouteur));

      await _ecrireBadges(kBadgesB);
      badges.viderMemoirePourResetComplet();
      await IaBadgesService.init();

      // Le vidage notifie ; `init()` ne notifie pas (mesuré par lecture :
      // aucune instruction notifyListeners dans son corps). Ce qui compte
      // ici, c'est qu'un abonné EXTÉRIEUR survive à la composition et voie
      // l'état final — pas le nombre exact de notifications.
      expect(notifications, greaterThan(0),
          reason: 'l\'invalidation doit être observable par l\'interface');
      expect(_idsDebloquesRam(), <String>['serie_3'],
          reason: 'l\'abonnement doit survivre à la composition');
    });

    test('A9 — composition RÉPÉTÉE : idempotente sur l\'état final', () async {
      await _ecrireBadges(kBadgesB);

      for (var i = 0; i < 3; i++) {
        badges.viderMemoirePourResetComplet();
        await IaBadgesService.init();
      }

      expect(_idsDebloquesRam(), <String>['serie_3'],
          reason: 'rejouer la composition ne doit ni fusionner ni accumuler');
      expect(await _brut(kCleBadges), jsonEncode(kBadgesB),
          reason: 'le stockage doit rester l\'état B après trois passages');
    });

    test('A10 — après la composition, un déblocage écrit un état COHÉRENT '
        'et n\'existe pas de résurrection', () async {
      await _ecrireBadges(kBadgesB);
      badges.viderMemoirePourResetComplet();
      await IaBadgesService.init();

      // `_sauvegarder()` écrit la map ENTIÈRE. Si la composition avait laissé
      // un résidu de A en mémoire, il serait réécrit ici — c'est le défaut
      // R-4/R-7 documenté du service.
      final nouveau = await badges.debloquer('analyse_50');
      expect(nouveau, isTrue);

      final disque = jsonDecode((await _brut(kCleBadges))!) as Map<String, dynamic>;
      expect(disque.keys.toSet(), <String>{'serie_3', 'analyse_50'},
          reason: 'aucune date de l\'état A ne doit réapparaître sur le disque');
    });

    test('A11 — une donnée restaurée CORROMPUE laisse la mémoire vide SANS '
        'signaler d\'échec : la composition ne détecte pas l\'échec',
        () async {
      final sp = await SharedPreferences.getInstance();
      await sp.setString(kCleBadges, '{ceci n\'est pas du JSON');

      badges.viderMemoirePourResetComplet();
      await IaBadgesService.init();

      // MESURÉ ICI, ET C'EST UN RÉSULTAT NÉGATIF IMPORTANT : `init()` avale
      // l'exception (`catch (_) {}`) et ne rend aucun verdict. La composition
      // réussit donc « silencieusement » avec une mémoire vide.
      //
      // ⚠️ CONSÉQUENCE DIRECTE POUR ARB-28 §6 : le coordinateur NE PEUT PAS
      //    se reposer sur `init()` pour savoir si la resynchronisation a
      //    réussi. Il doit VÉRIFIER la cohérence après coup, sinon il
      //    présenterait une restauration comme pleinement réussie alors que
      //    la mémoire ne correspond pas au stockage.
      expect(_idsDebloquesRam(), isEmpty,
          reason: 'la mémoire doit être vide : la composition a eu lieu');
      expect(IaBadgesService.init(), completes,
          reason: 'mais init() ne lève rien : l\'échec est INVISIBLE');
    });
  });

  // ═════════════════════════════════════════════════════════════════════════
  //  GROUPE B — IaUserPrefsService
  // ═════════════════════════════════════════════════════════════════════════
  group('ARB-29 B — composition vider+init sur IaUserPrefsService', () {
    setUp(() async {
      prefsSvc.viderMemoirePourResetComplet();
      SharedPreferences.setMockInitialValues(<String, Object>{});
      await _ecrirePrefs('Quinté+', 12);
      await IaUserPrefsService.init(); // état A
    });

    tearDown(() => prefsSvc.viderMemoirePourResetComplet());

    test('B1 — remplacement RÉEL de l\'état RAM', () async {
      expect(prefsSvc.prefs.typeFavori, 'Quinté+');

      await _ecrirePrefs('Simple Gagnant', 7);
      prefsSvc.viderMemoirePourResetComplet();
      await IaUserPrefsService.init();

      expect(prefsSvc.prefs.typeFavori, 'Simple Gagnant');
      expect(prefsSvc.prefs.frequenceParType, <String, int>{'Simple Gagnant': 7});
    });

    test('B2 — l\'ancien état disparaît quand la clé est ABSENTE du stockage '
        'restauré', () async {
      final sp = await SharedPreferences.getInstance();
      await sp.remove(kClePrefs);

      prefsSvc.viderMemoirePourResetComplet();
      await IaUserPrefsService.init();

      // `init()` seul aurait été un NO-OP et RAM aurait gardé « Quinté+ ».
      expect(prefsSvc.prefs.typeFavori, '',
          reason: 'aucune préférence de l\'état A ne doit survivre');
      expect(prefsSvc.prefs.frequenceParType, isEmpty);
    });

    test('B3 — retour aux valeurs par défaut du contrat historique', () async {
      final sp = await SharedPreferences.getInstance();
      await sp.remove(kClePrefs);

      prefsSvc.viderMemoirePourResetComplet();
      await IaUserPrefsService.init();

      // Valeurs par défaut mesurées dans le modèle `IaUserPrefs` :
      // `miseMoyenne` et `miseHabituelle` valent 5.0 quand la liste est vide.
      expect(prefsSvc.prefs.miseMoyenne, 5.0);
      expect(prefsSvc.prefs.miseHabituelle, 5.0);
      expect(prefsSvc.prefs.typeFavori, '');
      expect(prefsSvc.prefs.disciplineFavorite, '');
    });

    test('B4 — aucune donnée persistante modifiée', () async {
      final avant = await _brut(kClePrefs);

      prefsSvc.viderMemoirePourResetComplet();
      await IaUserPrefsService.init();

      expect(await _brut(kClePrefs), avant);
    });

    test('B5 — aucune sauvegarde automatique d\'une mémoire vide', () async {
      final avant = await _brut(kClePrefs);

      prefsSvc.viderMemoirePourResetComplet();
      // Fenêtre de mémoire vide : `miseMoyenne` vaut la valeur par défaut.
      expect(prefsSvc.prefs.miseMoyenne, 5.0);
      expect(await _brut(kClePrefs), avant,
          reason: 'la fenêtre vide ne doit jamais atteindre le disque');

      await IaUserPrefsService.init();
    });

    test('B6 — les listeners sont notifiés', () async {
      var notifications = 0;
      void ecouteur() => notifications++;
      prefsSvc.addListener(ecouteur);
      addTearDown(() => prefsSvc.removeListener(ecouteur));

      await _ecrirePrefs('Placé', 4);
      prefsSvc.viderMemoirePourResetComplet();
      await IaUserPrefsService.init();

      expect(notifications, greaterThan(0));
      expect(prefsSvc.prefs.typeFavori, 'Placé');
    });

    test('B7 — composition répétée : idempotente', () async {
      await _ecrirePrefs('Placé', 4);

      for (var i = 0; i < 3; i++) {
        prefsSvc.viderMemoirePourResetComplet();
        await IaUserPrefsService.init();
      }

      expect(prefsSvc.prefs.frequenceParType, <String, int>{'Placé': 4});
      expect(await _brut(kClePrefs), isNotNull);
    });

    test('B8 — une donnée restaurée CORROMPUE laisse la mémoire par défaut '
        'SANS signaler d\'échec', () async {
      final sp = await SharedPreferences.getInstance();
      await sp.setString(kClePrefs, 'oconnor');

      prefsSvc.viderMemoirePourResetComplet();
      await IaUserPrefsService.init();

      // Même constat qu'en A11 : `catch (_) {}` rend l'échec invisible.
      expect(prefsSvc.prefs.typeFavori, '');
    });
  });
}
