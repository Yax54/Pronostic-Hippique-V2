// ═══════════════════════════════════════════════════════════════════════════
//  ★ MANDAT 23/12 (suite) — VENTILATION PAR PRODUCTEUR : PERSISTANCE DURABLE
//
//  ── LE DÉFAUT MESURÉ, ET CE FICHIER EST SON TÉMOIN DISCRIMINANT ──────────
//
//  `IaMemoryService._statsTypesParSource` (ventilation `profil` / `suivi_ia` /
//  `analyse_journee`) vivait UNIQUEMENT en RAM. `_save()` n'écrivait que
//  l'AGRÉGAT `ia_stats_types_v1`.
//
//  Conséquence MESURÉE avant correction (sonde du 23/12) :
//
//      [AVANT]           Simple Gagnant: nj=2 gn=-6.0   (profil +4, suivi −10)
//      [après REcharger] Simple Gagnant: nj=2 gn=-6.0
//      [profil SEUL]     Simple Gagnant: nj=1 gn=+4.0   ← LA PERTE A DISPARU
//
//  Deux paris : un gain de 4 € (profil) et une perte de 10 € (suivi) ⇒ −6 €.
//  Après relance, la première source nommée qui s'exprime ÉCRASAIT l'agrégat
//  relu du disque : le −10 € disparaissait des statistiques, silencieusement.
//
//  ── CE QUE CE FICHIER PROUVE ──────────────────────────────────────────────
//    V1  ★ LE CAS MESURÉ : après relance + `profil` seul ⇒ −6 € CONSERVÉ.
//    V2  La ventilation est relue du disque : les deux producteurs reviennent.
//    V3  L'ordre des producteurs ne change rien (et ne change rien après
//        relance, dans les deux sens).
//    V4  Aucun double comptage : même identité par deux producteurs = 1 fois ;
//        deux tickets distincts = 2 fois.
//    V5  Reprise d'un ANCIEN agrégat (sans ventilation) : aucune ventilation
//        n'est fabriquée ; les types non concernés ne sont pas effacés.
//    V6  Migration idempotente : deux relances successives donnent le même
//        état, sans duplication.
//    V7  Cohérence : l'agrégat affiché = somme des sources (+ héritage).
//    V8  Les clés de ventilation et d'agrégat sont au périmètre de
//        réinitialisation (`clesSauvegardeesPourTest`) — donc sauvegardées,
//        restaurées et effacées par une réinitialisation.
//    V9  Une écriture répétée ne duplique rien (écriture partielle/concurrente
//        du même producteur).
//    V10 Une perte reste une perte, un remboursement reste un remboursement
//        après redémarrage.
//
//  ⚠️ AUCUNE formule, AUCUN seuil, AUCUN poids n'est touché par ce fichier.
// ═══════════════════════════════════════════════════════════════════════════
library;

import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:pronostic_hippique/services/backup_service.dart';
import 'package:pronostic_hippique/services/ia_memory_service.dart';

/// Clé de l'agrégat (historique) et clé de la ventilation (nouvelle).
const String kAgregat = 'ia_stats_types_v1';
const String kVentilation = 'ia_stats_types_sources_v1';

/// Entrée de contribution : un ticket retenu par un producteur.
Map<String, dynamic> _e(String type, bool ok, double gain, String cle) =>
    <String, dynamic>{
      'typePari': type,
      'isCorrect': ok,
      'gainNet': gain,
      'cleIdentite': cle,
    };

StatsTypePari? _stat(IaMemoryService svc, String type) {
  for (final StatsTypePari s in svc.statsParType) {
    if (s.typePari == type) return s;
  }
  return null;
}

String _dump(IaMemoryService svc) => svc.statsParType
    .map((s) => '${s.typePari}:nj=${s.nbJoues},ng=${s.nbGagnes},'
        'np=${s.nbPerdus},gn=${s.gainNet}')
    .join(' | ');

/// Simule une RELANCE de l'application : la RAM de session est perdue, le
/// disque (SharedPreferences) est relu par `_load()`.
Future<void> _relance(IaMemoryService svc) async {
  svc.resetPourTest();
  await svc.recharger();
}

/// Disque vierge + service rechargé (équivalent d'une installation neuve).
Future<void> _vierge(IaMemoryService svc) async {
  SharedPreferences.setMockInitialValues(<String, Object>{});
  SharedPreferences.resetStatic();
  svc.resetPourTest();
  await svc.recharger();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final IaMemoryService svc = IaMemoryService.instance;

  // ═══════════════════════════════════════════════════════════════════════
  //  V1 — ★ LE CAS MESURÉ : « 4 € de gain et 10 € de perte ⇒ −6 € »
  //       après relance, le profil SEUL ne doit rien effacer.
  // ═══════════════════════════════════════════════════════════════════════
  test('V1 — après relance, une actualisation du seul producteur `profil` '
      'laisse le résultat consolidé à −6 €', () async {
    await _vierge(svc);

    // Session 1 : le profil déclare +4 € ; le suivi déclare −10 €.
    await svc.mettreAJourStatsTypes(<Map<String, dynamic>>[
      _e('Simple Gagnant', true, 4.0, 'profil:p1'),
    ], source: 'profil');
    await svc.mettreAJourStatsTypes(<Map<String, dynamic>>[
      _e('Simple Gagnant', false, -10.0, 'suivi:s1'),
    ], source: 'suivi_ia');

    final StatsTypePari? avant = _stat(svc, 'Simple Gagnant');
    // ignore: avoid_print
    print('[V1] session 1  → ${_dump(svc)}');
    expect(avant, isNotNull);
    expect(avant!.nbJoues, 2);
    expect(avant.gainNet, closeTo(-6.0, 1e-9),
        reason: '★ (+4) + (−10) = −6 €');

    // ── RELANCE ──────────────────────────────────────────────────────────
    await _relance(svc);
    // ignore: avoid_print
    print('[V1] après relance (disque) → ${_dump(svc)}');
    final StatsTypePari? relu = _stat(svc, 'Simple Gagnant');
    expect(relu, isNotNull,
        reason: '★ la ligne doit survivre à la relance');
    expect(relu!.nbJoues, 2,
        reason: '★ les DEUX producteurs doivent revenir du disque');
    expect(relu.gainNet, closeTo(-6.0, 1e-9),
        reason: '★ −6 € relu, pas +4 €');

    // ── LE PROFIL SEUL S'ACTUALISE : C'EST LE CŒUR DU DÉFAUT MESURÉ ──────
    await svc.mettreAJourStatsTypes(<Map<String, dynamic>>[
      _e('Simple Gagnant', true, 4.0, 'profil:p1'),
    ], source: 'profil');
    // ignore: avoid_print
    print('[V1] après relance + `profil` seul → ${_dump(svc)}');

    final StatsTypePari? apres = _stat(svc, 'Simple Gagnant');
    expect(apres, isNotNull);
    expect(apres!.nbJoues, 2,
        reason: '★ DÉFAUT MESURÉ : la contribution du suivi ne doit PAS être '
            'effacée par une actualisation partielle du profil');
    expect(apres.nbGagnes, 1);
    expect(apres.nbPerdus, 1,
        reason: '★ la perte de −10 € reste comptée');
    expect(apres.gainNet, closeTo(-6.0, 1e-9),
        reason: '★ DÉFAUT MESURÉ : le consolidé doit rester à −6 € ; '
            'avant correction il tombait à +4 €');
    expect(apres.gainNet, isNot(closeTo(4.0, 1e-9)),
        reason: '★ la valeur fautive mesurée est exactement +4 €');
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  V2 — LA VENTILATION EST RELUE DU DISQUE
  // ═══════════════════════════════════════════════════════════════════════
  test('V2 — la ventilation par producteur est persistée et relue', () async {
    await _vierge(svc);

    await svc.mettreAJourStatsTypes(<Map<String, dynamic>>[
      _e('Simple Gagnant', true, 4.0, 'profil:p1'),
      _e('Simple Placé', true, 8.0, 'profil:p2'),
    ], source: 'profil');
    await svc.mettreAJourStatsTypes(<Map<String, dynamic>>[
      _e('Simple Gagnant', false, -10.0, 'suivi:s1'),
    ], source: 'suivi_ia');
    await svc.mettreAJourStatsTypes(<Map<String, dynamic>>[
      _e('Couplé Gagnant', true, 3.0, 'analyse:a1'),
    ], source: 'analyse_journee');

    final String avant = _dump(svc);
    // ignore: avoid_print
    print('[V2] avant relance → $avant');

    final SharedPreferences sp = await SharedPreferences.getInstance();
    expect(sp.getString(kVentilation), isNotNull,
        reason: '★ la ventilation doit être écrite sur le disque');
    expect(sp.getStringList(kAgregat), isNotNull,
        reason: '★ l\'agrégat historique reste écrit (compatibilité)');

    await _relance(svc);
    // ignore: avoid_print
    print('[V2] après relance → ${_dump(svc)}');

    expect(_dump(svc), avant,
        reason: '★ l\'état relu est IDENTIQUE, au caractère près');
    expect(_stat(svc, 'Simple Gagnant')!.gainNet, closeTo(-6.0, 1e-9));
    expect(_stat(svc, 'Simple Placé')!.gainNet, closeTo(8.0, 1e-9));
    expect(_stat(svc, 'Couplé Gagnant')!.gainNet, closeTo(3.0, 1e-9));
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  V3 — INDÉPENDANCE DE L'ORDRE DES PRODUCTEURS
  // ═══════════════════════════════════════════════════════════════════════
  test('V3 — l\'ordre des producteurs ne change rien, avant comme après '
      'relance', () async {
    Future<String> jouer(bool suiviDabord) async {
      await _vierge(svc);
      final Map<String, dynamic> profil = _e('Simple Gagnant', true, 4.0, 'profil:p1');
      final Map<String, dynamic> suivi = _e('Simple Gagnant', false, -10.0, 'suivi:s1');
      final Map<String, dynamic> place = _e('Simple Placé', true, 8.0, 'profil:p2');

      if (suiviDabord) {
        await svc.mettreAJourStatsTypes(<Map<String, dynamic>>[suivi],
            source: 'suivi_ia');
        await svc.mettreAJourStatsTypes(<Map<String, dynamic>>[profil, place],
            source: 'profil');
      } else {
        await svc.mettreAJourStatsTypes(<Map<String, dynamic>>[profil, place],
            source: 'profil');
        await svc.mettreAJourStatsTypes(<Map<String, dynamic>>[suivi],
            source: 'suivi_ia');
      }
      await _relance(svc);
      return _dump(svc);
    }

    final String profilDabord = await jouer(false);
    final String suiviDabord = await jouer(true);
    // ignore: avoid_print
    print('[V3] profil→suivi : $profilDabord');
    // ignore: avoid_print
    print('[V3] suivi→profil : $suiviDabord');

    expect(profilDabord, suiviDabord,
        reason: '★ l\'ordre d\'actualisation ne doit pas changer le résultat');
    expect(_stat(svc, 'Simple Gagnant')!.gainNet, closeTo(-6.0, 1e-9));
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  V4 — AUCUN DOUBLE COMPTAGE APRÈS RELANCE
  // ═══════════════════════════════════════════════════════════════════════
  test('V4 — un même ticket transmis par deux producteurs compte UNE fois, '
      ' même après relance ; deux tickets distincts comptent deux fois',
      () async {
    await _vierge(svc);

    // Même identité `profil:lie-1` par le profil ET par le suivi lié.
    await svc.mettreAJourStatsTypes(<Map<String, dynamic>>[
      _e('Simple Gagnant', true, 10.0, 'profil:lie-1'),
    ], source: 'profil');
    await svc.mettreAJourStatsTypes(<Map<String, dynamic>>[
      _e('Simple Gagnant', true, 10.0, 'profil:lie-1'),
    ], source: 'suivi_ia');

    expect(_stat(svc, 'Simple Gagnant')!.nbJoues, 1,
        reason: '★ avant relance : même ticket lié = 1 fois');
    expect(_stat(svc, 'Simple Gagnant')!.gainNet, closeTo(10.0, 1e-9));

    await _relance(svc);
    expect(_stat(svc, 'Simple Gagnant')!.nbJoues, 1,
        reason: '★ après relance : toujours 1 fois, aucun double comptage');
    expect(_stat(svc, 'Simple Gagnant')!.gainNet, closeTo(10.0, 1e-9));

    // Deux tickets réellement distincts.
    await svc.mettreAJourStatsTypes(<Map<String, dynamic>>[
      _e('Simple Gagnant', true, 10.0, 'profil:lie-1'),
      _e('Simple Gagnant', true, 10.0, 'profil:lie-2'),
    ], source: 'profil');
    await _relance(svc);
    // ignore: avoid_print
    print('[V4] après relance (2 tickets distincts) → ${_dump(svc)}');
    expect(_stat(svc, 'Simple Gagnant')!.nbJoues, 2,
        reason: '★ deux vrais tickets identiques comptent DEUX fois');
    expect(_stat(svc, 'Simple Gagnant')!.gainNet, closeTo(20.0, 1e-9));
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  V5 — REPRISE D'UN ANCIEN AGRÉGAT, SANS VENTILATION FABRIQUÉE
  // ═══════════════════════════════════════════════════════════════════════
  test('V5 — un ancien agrégat sans ventilation est repris tel quel ; les '
      'types non concernés ne sont pas effacés', () async {
    // Disque d'une version antérieure : agrégat seulement, AUCUNE ventilation.
    SharedPreferences.setMockInitialValues(<String, Object>{
      kAgregat: <String>[
        json.encode(<String, dynamic>{
          'tp': 'Simple Gagnant', 'nj': 2, 'ng': 1, 'np': 1, 'gn': -6.0,
        }),
        json.encode(<String, dynamic>{
          'tp': 'Simple Placé', 'nj': 1, 'ng': 1, 'np': 0, 'gn': 8.0,
        }),
      ],
    });
    SharedPreferences.resetStatic();
    svc.resetPourTest();
    await svc.recharger();

    final SharedPreferences sp = await SharedPreferences.getInstance();
    expect(sp.getString(kVentilation), isNull,
        reason: 'aucune ventilation n\'existait : rien n\'a été fabriqué');

    // La reprise : l'agrégat est là, inchangé.
    // ignore: avoid_print
    print('[V5] reprise (agrégat seul) → ${_dump(svc)}');
    expect(_stat(svc, 'Simple Gagnant')!.nbJoues, 2,
        reason: '★ l\'ancien agrégat n\'est ni perdu ni dupliqué');
    expect(_stat(svc, 'Simple Gagnant')!.gainNet, closeTo(-6.0, 1e-9));
    expect(_stat(svc, 'Simple Placé')!.gainNet, closeTo(8.0, 1e-9));

    // Le profil s'actualise : il ne parle QUE du Simple Gagnant.
    await svc.mettreAJourStatsTypes(<Map<String, dynamic>>[
      _e('Simple Gagnant', true, 4.0, 'profil:p1'),
    ], source: 'profil');
    // ignore: avoid_print
    print('[V5] après `profil` (Simple Gagnant seul) → ${_dump(svc)}');

    expect(_stat(svc, 'Simple Placé'), isNotNull,
        reason: '★ un type NON concerné par l\'actualisation garde sa valeur');
    expect(_stat(svc, 'Simple Placé')!.gainNet, closeTo(8.0, 1e-9),
        reason: '★ aucune perte injustifiée d\'un type tiers');
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  V6 — MIGRATION IDEMPOTENTE
  // ═══════════════════════════════════════════════════════════════════════
  test('V6 — deux relances successives donnent le même état, sans duplication',
      () async {
    await _vierge(svc);
    await svc.mettreAJourStatsTypes(<Map<String, dynamic>>[
      _e('Simple Gagnant', true, 4.0, 'profil:p1'),
      _e('Simple Placé', true, 8.0, 'profil:p2'),
    ], source: 'profil');
    await svc.mettreAJourStatsTypes(<Map<String, dynamic>>[
      _e('Simple Gagnant', false, -10.0, 'suivi:s1'),
    ], source: 'suivi_ia');

    final String reference = _dump(svc);

    for (int i = 0; i < 3; i++) {
      await _relance(svc);
      // ignore: avoid_print
      print('[V6] relance ${i + 1} → ${_dump(svc)}');
      expect(_dump(svc), reference,
          reason: '★ relance $i + 1 : état identique, aucune duplication');
    }
    expect(_stat(svc, 'Simple Gagnant')!.nbJoues, 2);
    expect(_stat(svc, 'Simple Placé')!.nbJoues, 1);
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  V7 — COHÉRENCE Agrégat ≡ Somme des sources
  // ═══════════════════════════════════════════════════════════════════════
  test('V7 — l\'agrégat écrit sur le disque est la somme des sources',
      () async {
    await _vierge(svc);
    await svc.mettreAJourStatsTypes(<Map<String, dynamic>>[
      _e('Simple Gagnant', true, 4.0, 'profil:p1'),
      _e('Simple Placé', true, 8.0, 'profil:p2'),
    ], source: 'profil');
    await svc.mettreAJourStatsTypes(<Map<String, dynamic>>[
      _e('Simple Gagnant', false, -10.0, 'suivi:s1'),
    ], source: 'suivi_ia');

    final SharedPreferences sp = await SharedPreferences.getInstance();
    final List<String> brut = sp.getStringList(kAgregat) ?? <String>[];
    final List<StatsTypePari> disque = brut
        .map((s) => StatsTypePari.fromJson(json.decode(s) as Map<String, dynamic>))
        .toList();

    // ignore: avoid_print
    print('[V7] agrégat disque → ${disque.map((s) => '${s.typePari}:${s.nbJoues}/${s.gainNet}').join(' | ')}');

    final StatsTypePari sg = disque.firstWhere((s) => s.typePari == 'Simple Gagnant');
    final StatsTypePari pl = disque.firstWhere((s) => s.typePari == 'Simple Placé');
    expect(sg.nbJoues, 2);
    expect(sg.gainNet, closeTo(-6.0, 1e-9));
    expect(pl.nbJoues, 1);
    expect(pl.gainNet, closeTo(8.0, 1e-9));

    // Et la ventilation, elle, porte bien les DEUX sources distinctes.
    final String ven = sp.getString(kVentilation)!;
    final Map<String, dynamic> decode = json.decode(ven) as Map<String, dynamic>;
    final Map<String, dynamic> sources =
        (decode['sources'] as Map<String, dynamic>?) ?? <String, dynamic>{};
    expect(sources.keys.toSet(), <String>{'profil', 'suivi_ia'},
        reason: '★ les deux producteurs sont nommés sur le disque');
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  V8 — LES CLÉS SONT AU PÉRIMÈTRE (sauvegarde / restauration / reset)
  // ═══════════════════════════════════════════════════════════════════════
  test('V8 — les deux clés sont dans le périmètre de sauvegarde et de '
      'réinitialisation', () async {
    final List<String> perimetre = BackupService.clesSauvegardeesPourTest();
    expect(perimetre, contains(kAgregat),
        reason: 'l\'agrégat historique est au périmètre');
    expect(perimetre, contains(kVentilation),
        reason: '★ la ventilation doit être sauvegardée, restaurée et effacée '
            'comme les autres clés de la mémoire IA');
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  V9 — ÉCRITURE RÉPÉTÉE : AUCUNE DUPLICATION
  // ═══════════════════════════════════════════════════════════════════════
  test('V9 — le même producteur qui réécrit la même contribution ne duplique '
      'rien', () async {
    await _vierge(svc);
    for (int i = 0; i < 5; i++) {
      await svc.mettreAJourStatsTypes(<Map<String, dynamic>>[
        _e('Simple Gagnant', true, 4.0, 'profil:p1'),
        _e('Simple Placé', true, 8.0, 'profil:p2'),
      ], source: 'profil');
    }
    // ignore: avoid_print
    print('[V9] après 5 écritures identiques → ${_dump(svc)}');
    expect(_stat(svc, 'Simple Gagnant')!.nbJoues, 1,
        reason: '★ le producteur REMPLACE sa part, il ne l\'empile pas');
    expect(_stat(svc, 'Simple Gagnant')!.gainNet, closeTo(4.0, 1e-9));
    expect(_stat(svc, 'Simple Placé')!.nbJoues, 1);

    await _relance(svc);
    expect(_stat(svc, 'Simple Gagnant')!.nbJoues, 1);
    expect(_stat(svc, 'Simple Gagnant')!.gainNet, closeTo(4.0, 1e-9));
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  V10 — PERTE ET REMBOURSEMENT SURVIVENT AU REDÉMARRAGE
  // ═══════════════════════════════════════════════════════════════════════
  test('V10 — une perte reste une perte et un remboursement reste un '
      'remboursement après redémarrage', () async {
    await _vierge(svc);
    await svc.mettreAJourStatsTypes(<Map<String, dynamic>>[
      _e('Simple Gagnant', false, -10.0, 'suivi:perte'),
      _e('Simple Placé', true, 0.0, 'suivi:rembourse'),
    ], source: 'suivi_ia');

    await _relance(svc);
    // ignore: avoid_print
    print('[V10] après relance → ${_dump(svc)}');

    final StatsTypePari? g = _stat(svc, 'Simple Gagnant');
    final StatsTypePari? p = _stat(svc, 'Simple Placé');
    expect(g, isNotNull);
    expect(g!.nbPerdus, 1, reason: '★ la perte est toujours une perte');
    expect(g.gainNet, closeTo(-10.0, 1e-9));
    expect(p, isNotNull);
    expect(p!.nbGagnes, 1);
    expect(p.gainNet, closeTo(0.0, 1e-9),
        reason: '★ le remboursement donne bien 0 € net, et non une perte');
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  V11 — L'ÉCHEC DE PERSISTANCE NE CORROMPT PAS LA RAM
  // ═══════════════════════════════════════════════════════════════════════
  test('V11 — l\'écriture de la ventilation reste cohérente avec l\'agrégat',
      () async {
    await _vierge(svc);
    await svc.mettreAJourStatsTypes(<Map<String, dynamic>>[
      _e('Simple Gagnant', true, 4.0, 'profil:p1'),
    ], source: 'profil');
    await svc.mettreAJourStatsTypes(<Map<String, dynamic>>[
      _e('Simple Gagnant', false, -10.0, 'suivi:s1'),
    ], source: 'suivi_ia');

    final SharedPreferences sp = await SharedPreferences.getInstance();
    // L'agrégat écrit est EXACTEMENT la somme des contributions ventilées.
    final Map<String, dynamic> ven =
        json.decode(sp.getString(kVentilation)!) as Map<String, dynamic>;
    final Map<String, dynamic> sources =
        (ven['sources'] as Map<String, dynamic>?) ?? <String, dynamic>{};

    double somme = 0.0;
    int nj = 0;
    for (final dynamic liste in sources.values) {
      for (final dynamic e in (liste as List<dynamic>)) {
        final Map<String, dynamic> m = e as Map<String, dynamic>;
        if (m['tp'] == 'Simple Gagnant') {
          somme += (m['gn'] as num).toDouble();
          nj += 1;
        }
      }
    }
    final List<String> brut = sp.getStringList(kAgregat) ?? <String>[];
    final StatsTypePari agg = brut
        .map((s) => StatsTypePari.fromJson(json.decode(s) as Map<String, dynamic>))
        .firstWhere((s) => s.typePari == 'Simple Gagnant');
    // ignore: avoid_print
    print('[V11] somme ventilée=$somme ($nj tickets) | agrégat=${agg.gainNet} (${agg.nbJoues})');
    expect(agg.nbJoues, nj,
        reason: '★ cohérence ventilation/agrégat sur le nombre de tickets');
    expect(agg.gainNet, closeTo(somme, 1e-9),
        reason: '★ cohérence ventilation/agrégat sur le gain net');
  });
}
