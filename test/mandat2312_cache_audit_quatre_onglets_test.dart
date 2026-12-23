// ═══════════════════════════════════════════════════════════════════════════
//  ★ MANDAT 23/12 — LES QUATRE ONGLETS D'AUDIT ET LEUR CACHE PARTAGÉ
//
//  Périmètre, tel que précisé par l'utilisateur :
//    • 19 Critères   (lib/widgets/ia/ia_tab_audit.dart)
//    • Morts         (lib/widgets/ia/ia_tab_criteres_morts.dart)
//    • Corrélations  (lib/widgets/ia/ia_tab_correlations.dart)
//    • Discipline    (lib/widgets/ia/ia_tab_discipline.dart)
//  Ce sont les QUATRE consommateurs de `IaAuditCacheService`. Le cinquième
//  onglet « Paris Placé » relève du contrôle financier distinct.
//
//  ── DÉFAUT MESURÉ AVANT CORRECTION ────────────────────────────────────────
//  Chaque onglet faisait un read-modify-write :
//      final cacheActuel = await _cache.lireCacheCompatible(nb, identite);
//      await _cache.writeCache(... auditUtiliteGlobal: cacheActuel?[...], ...)
//  `lireCacheCompatible` rend `null` dès que l'EMPREINTE change — et elle
//  change à chaque nouveau résultat officiel ou score recalculé. Les TROIS
//  champs des autres onglets étaient donc réécrits à `null`. Ouvrir « Morts »
//  après un résultat effaçait le cache des 19 Critères, des Corrélations et de
//  la Discipline ; rouvrir le premier relançait un recalcul complet, et à tour
//  de rôle : le cache n'atteignait JAMAIS « quatre champs remplis ».
//
//  ── CE QUE CE FICHIER PROUVE ───────────────────────────────────────────────
//    C1  Écriture par champ : un onglet n'efface plus les trois autres.
//    C2  Ordre d'ouverture : les 24 permutations donnent le même état final.
//    C3  Redémarrage : un service neuf relit les quatre champs.
//    C4  Identité changée : aucun champ périmé n'est présenté comme valide.
//    C5  La garde PC-15 reste entière (empreinte + effectif exigés).
//    C6  L'ordre inverse (actualisation puis relecture) ne perd rien.
//
//  Aucun seuil, aucun poids, aucune formule n'est touché : ce fichier ne
//  porte que sur les quatre champs du cache d'audit.
// ═══════════════════════════════════════════════════════════════════════════
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:pronostic_hippique/services/ia_audit_cache_service.dart';

const String kEmpreinte = 'empreinte-cohorte-v2-A';
const int kEffectif = 12;

/// Les quatre champs, dans l'ordre d'affichage des onglets.
const List<String> kChamps = <String>[
  'auditUtiliteGlobal',
  'auditCriteresVivants',
  'auditCorrelations',
  'auditParDiscipline',
];

/// Valeur de test d'un champ : un marqueur reconnaissable, jamais `null`.
Map<String, dynamic> _valeurDe(String champ) => <String, dynamic>{
      'onglet': champ,
      'marqueur': 'M-$champ',
      'nb': kEffectif,
    };

/// Écrit UN SEUL champ, exactement comme le fait son onglet en production :
/// les trois autres sont passés à `null` — c'est le cœur du témoin.
Future<void> _ecrireUnOnglet(
  IaAuditCacheService svc,
  String champ, {
  String empreinte = kEmpreinte,
  int effectif = kEffectif,
}) {
  final v = _valeurDe(champ);
  return svc.writeCache(
    nbPronosticsAvecResultat: effectif,
    empreinteCohorte: empreinte,
    auditUtiliteGlobal: champ == 'auditUtiliteGlobal' ? v : null,
    auditCriteresVivants: champ == 'auditCriteresVivants' ? v : null,
    auditCorrelations: champ == 'auditCorrelations' ? v : null,
    auditParDiscipline: champ == 'auditParDiscipline' ? v : null,
  );
}

/// Champs réellement présents (non nuls) dans le document relu.
Future<List<String>> _champsPresents(IaAuditCacheService svc) async {
  final cache = await svc.readCache();
  if (cache == null) return <String>[];
  return kChamps.where((c) => cache[c] != null).toList();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  C1 — ÉCRITURE PAR CHAMP : AUCUN EFFACEMENT PARTIEL
  // ═══════════════════════════════════════════════════════════════════════
  test('C1 — ouvrir les quatre onglets laisse les QUATRE champs remplis',
      () async {
    final svc = IaAuditCacheService();

    for (final String champ in kChamps) {
      await _ecrireUnOnglet(svc, champ);
      final presents = await _champsPresents(svc);
      // ignore: avoid_print
      print('[C1] après « $champ » → $presents');
      expect(presents, contains(champ),
          reason: '★ le champ que je viens d\'écrire est présent');
      expect(presents.length, kChamps.indexOf(champ) + 1,
          reason: '★ aucun des champs déjà écrits n\'a été effacé');
    }

    expect(await _champsPresents(svc), kChamps);
    // Les valeurs sont bien celles de chaque onglet, pas des marqueurs croisés.
    final cache = await svc.readCache();
    for (final String champ in kChamps) {
      expect((cache![champ] as Map<String, dynamic>)['marqueur'], 'M-$champ');
    }
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  C2 — ORDRES D'ACTUALISATION DIFFÉRENTS : MÊME ÉTAT FINAL
  // ═══════════════════════════════════════════════════════════════════════
  test('C2 — les 24 permutations d\'ouverture donnent le même état final',
      () async {
    final List<List<String>> permutations = <List<String>>[];
    void permuter(List<String> courant, List<String> reste) {
      if (reste.isEmpty) {
        permutations.add(List<String>.from(courant));
        return;
      }
      for (int i = 0; i < reste.length; i++) {
        permuter(
          <String>[...courant, reste[i]],
          <String>[...reste.sublist(0, i), ...reste.sublist(i + 1)],
        );
      }
    }

    permuter(<String>[], kChamps);
    expect(permutations.length, 24);

    int ordre = 0;
    for (final List<String> p in permutations) {
      SharedPreferences.setMockInitialValues(<String, Object>{});
      final svc = IaAuditCacheService();
      for (final String champ in p) {
        await _ecrireUnOnglet(svc, champ);
      }
      final presents = await _champsPresents(svc);
      expect(presents.toSet(), kChamps.toSet(),
          reason: '★ ordre ${p.join(" → ")} : les quatre champs sont là');
      ordre++;
    }
    // ignore: avoid_print
    print('[C2] $ordre ordres d\'ouverture vérifiés, tous à 4/4 champs');
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  C3 — REDÉMARRAGE : UN SERVICE NEUF RELIT LES QUATRE CHAMPS
  // ═══════════════════════════════════════════════════════════════════════
  test('C3 — après redémarrage, les quatre champs sont relus tels quels',
      () async {
    final avant = IaAuditCacheService();
    for (final String champ in kChamps) {
      await _ecrireUnOnglet(avant, champ);
    }

    // Le service n'a AUCUN état mémoire : le redémarrage se joue au disque.
    final apres = IaAuditCacheService();
    expect(await _champsPresents(apres), kChamps);
    final cache = await apres.readCache();
    expect(cache!['empreinteCohorte'], kEmpreinte);
    expect(cache['nbPronosticsAvecResultat'], kEffectif);
    for (final String champ in kChamps) {
      expect((cache[champ] as Map<String, dynamic>)['marqueur'], 'M-$champ',
          reason: '★ le redémarrage ne reconstruit rien de faux');
    }
    expect(await apres.lastUpdated(), isNotNull);
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  C4 — IDENTITÉ CHANGÉE : AUCUN CHAMP PÉRIMÉ NE SURVIT
  // ═══════════════════════════════════════════════════════════════════════
  test('C4 — un nouveau résultat officiel (empreinte neuve) ne laisse aucun '
      'champ périmé', () async {
    final svc = IaAuditCacheService();
    for (final String champ in kChamps) {
      await _ecrireUnOnglet(svc, champ);
    }
    expect(await _champsPresents(svc), kChamps);

    // ★ Nouveau résultat officiel : la cohorte a changé, donc l'empreinte.
    await _ecrireUnOnglet(svc, 'auditCriteresVivants',
        empreinte: 'empreinte-cohorte-v2-B');

    final cache = await svc.readCache();
    expect(cache!['empreinteCohorte'], 'empreinte-cohorte-v2-B');
    expect(
        await _champsPresents(svc), <String>['auditCriteresVivants'],
        reason: '★ les trois champs calculés sur l\'ANCIENNE cohorte sont '
            'réputés périmés : aucune donnée périmée n\'est présentée comme '
            'valide');
    // Le champ neuf n'est pas un marqueur recyclé.
    expect((cache['auditCriteresVivants'] as Map<String, dynamic>)['marqueur'],
        'M-auditCriteresVivants');
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  C5 — LA GARDE PC-15 RESTE ENTIÈRE
  // ═══════════════════════════════════════════════════════════════════════
  test('C5 — l\'identité (empreinte + effectif) reste exigée', () async {
    final svc = IaAuditCacheService();
    for (final String champ in kChamps) {
      await _ecrireUnOnglet(svc, champ);
    }
    expect(await svc.isCacheValid(kEffectif, empreinteCohorte: kEmpreinte),
        isTrue);
    expect(await svc.isCacheValid(kEffectif, empreinteCohorte: 'autre'), isFalse,
        reason: '★ une empreinte différente invalide');
    expect(await svc.isCacheValid(kEffectif + 1, empreinteCohorte: kEmpreinte),
        isFalse,
        reason: '★ un effectif différent invalide');
    expect(await svc.isCacheValid(kEffectif), isFalse,
        reason: '★ sans empreinte : jamais valide (PC-15)');
    expect(await svc.lireCacheCompatible(kEffectif, null), isNull);
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  C6 — ACTUALISATION PUIS RELECTURE : L'ORDRE INVERSE NE PERD RIEN
  // ═══════════════════════════════════════════════════════════════════════
  test('C6 — actualiser puis relire dans l\'ordre inverse : rien n\'est perdu',
      () async {
    final svc = IaAuditCacheService();

    // Sens 1 : écriture de tous les champs.
    for (final String champ in kChamps) {
      await _ecrireUnOnglet(svc, champ);
    }
    // Sens 2 : on réécrit (actualisation) en ordre inverse.
    for (final String champ in kChamps.reversed) {
      await _ecrireUnOnglet(svc, champ);
      expect(await _champsPresents(svc), kChamps,
          reason: '★ réécrire « $champ » n\'efface aucun autre champ');
    }
    expect(await svc.isCacheValid(kEffectif, empreinteCohorte: kEmpreinte),
        isTrue);
  });
}
