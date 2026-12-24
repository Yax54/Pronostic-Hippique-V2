// ═══════════════════════════════════════════════════════════════════════════
//  TG86-a — COHÉRENCE DES HISTORIQUES DE COTES APRÈS REFUS DE PERSISTANCE
// ═══════════════════════════════════════════════════════════════════════════
//
//  REMPLACE LE MONTAGE INCOMPLET `TG85-n59/60` (déclaré `skip:` en TG85).
//  Motif du skip : l'ancien montage passait par `chargerMouvementsDepuisMapIsolate`,
//  qui n'ÉCRIT PAS — le chemin d'écriture n'était donc jamais atteint.
//
//  ICI : on exerce le VRAI chemin de production du writer
//  (`demarrer()` → `_pollCotesImminentes` → `_fetchEtStockerCotes` →
//  `_calculerMouvements` → `_sauvegarderMouvements` + `_syncMouvementsVersPrefs`),
//  avec le réseau PMU intercepté (`http.runWithClient` + `MockClient`).
//
//  DÉFAUT MESURÉ AVANT CORRECTIF
//  ──────────────────────────────
//  `DataRefreshService` appelle `chargerMouvementsPersistes()` À CHAQUE CYCLE.
//  Après un refus d'écriture, ce rechargement relisait le disque et ÉCRASAIT en
//  RAM les mouvements frais : ils étaient PERDUS, pas seulement non persistés.
//
//  CORRECTIF (cote_tracker_service.dart, TG85-b)
//  ────────────────────────────────────────────
//  `_clesMouvementsNonPersistees` : `chargerMouvementsPersistes()` retente
//  l'écriture puis SAUTE le rechargement tant que le refus dure.
// ═══════════════════════════════════════════════════════════════════════════

import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:pronostic_hippique/models/zt_models.dart';
import 'package:pronostic_hippique/services/cote_tracker_service.dart';

import 'support/store_refuseur.dart';

const int _kNumR = 1;
const int _kNumC = 1;
const String _kNumero = '7';
const String _kNom = 'FRAIS TG86';

String _ddmmyyyy(DateTime d) =>
    '${d.day.toString().padLeft(2, '0')}'
    '${d.month.toString().padLeft(2, '0')}'
    '${d.year}';

/// Client HTTP du writer : répond la cote demandée.
http.Client _client(double cote) => MockClient((http.Request req) async {
      return http.Response(
        json.encode(<String, dynamic>{
          'participants': <Map<String, dynamic>>[
            <String, dynamic>{
              'numPmu': int.parse(_kNumero),
              'nom': _kNom,
              'rapports': <Map<String, dynamic>>[
                <String, dynamic>{
                  'typePari': 'E_SIMPLE_GAGNANT',
                  'rapport': cote,
                },
              ],
            },
          ],
        }),
        200,
        headers: <String, String>{'content-type': 'application/json'},
      );
    });

/// Réunion minimale réelle : une réunion, une course, un partant.
ZtReunion _reunion(DateTime depart) {
  final String dateStr = _ddmmyyyy(depart);
  return ZtReunion(
    code: 'R$_kNumR',
    lieu: 'VINCENNES',
    discipline: 'Trot Attelé',
    dateStr: dateStr,
    courses: <ZtCourse>[
      ZtCourse(
        numCourse: _kNumC,
        anchor: 'R${_kNumR}C${_kNumC}',
        nom: 'PRIX TG86',
        heure: '${depart.hour.toString().padLeft(2, '0')}:'
            '${depart.minute.toString().padLeft(2, '0')}',
        distance: '2700',
        prix: '45000',
        type: 'Trot Attelé',
        piste: 'Sable',
        categorie: 'Course à conditions',
        isQuinte: false,
        pronosticZt: const <int>[7],
        partants: <ZtPartant>[
          ZtPartant(
            numero: _kNumero,
            nom: _kNom,
            driver: 'Driver',
            entraineur: 'Entraineur',
            proprietaire: 'Proprietaire',
            gains: '',
            record: '',
            musique: '',
            cote: '5.0',
            ageSexe: 'H7',
          ),
        ],
        dateStr: dateStr,
        departEpochMs: depart.millisecondsSinceEpoch,
      ),
    ],
  );
}

Future<void> _attendreEcritures(CoteTrackerService svc) async {
  // Les écritures de `_calculerMouvements` sont différées : on les attend
  // réellement plutôt que de dormir un temps arbitraire.
  for (int i = 0; i < 200 && svc.nbEcrituresEnCours > 0; i++) {
    await Future<void>.delayed(const Duration(milliseconds: 5));
  }
  await Future<void>.delayed(const Duration(milliseconds: 20));
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late StoreRefuseur store;

  setUp(() async {
    store = installerStoreRefuseur();
    await CoteTrackerService.instance.viderCachePourResetComplet();
  });

  tearDown(() => CoteTrackerService.instance.arreter());

  test('TG86-a1 — refus d\'écriture : les mouvements frais RESTENT en RAM '
      'après le rechargement du cycle de rafraîchissement', () async {
    final DateTime depart = DateTime.now().add(const Duration(minutes: 10));
    final String cle = 'R${_kNumR}C${_kNumC}_${_ddmmyyyy(depart)}';

    // Un contenu ANCIEN est déjà sur le disque (le disque va rester en arrière).
    store.valeurs['flutter.${CoteTrackerService.prefsKeyMouvements}'] =
        json.encode(<String, dynamic>{
      cle: <Map<String, dynamic>>[
        <String, dynamic>{
          'numero': '9',
          'nom': 'ANCIEN',
          'coteDebut': 5.0,
          'coteCourante': 2.5,
          'variationPct': -50.0,
          'premierSnap': DateTime.now().toIso8601String(),
          'dernierSnap': DateTime.now().toIso8601String(),
          'nbSnapshots': 3,
        },
      ],
    });
    store.refuser(<String>[
      CoteTrackerService.prefsKeyMouvements,
      'cote_mouvements_live_v1',
    ]);

    final CoteTrackerService svc = CoteTrackerService.instance;
    await svc.chargerMouvementsPersistes();

    // Deux polls réels : deux snapshots ⇒ une variation calculable.
    final ZtReunion reunion = _reunion(depart);
    await http.runWithClient(() async {
      svc.demarrer(<ZtReunion>[reunion]);
      await Future<void>.delayed(const Duration(milliseconds: 80));
      svc.demarrer(<ZtReunion>[reunion]);
      await Future<void>.delayed(const Duration(milliseconds: 80));
    }, () => _client(4.0));
    svc.arreter();
    await _attendreEcritures(svc);

    final int fraisAvant = svc
        .mouvementsPourCourse(cle)
        .where((MouvementCote m) => m.nom == _kNom)
        .length;

    // ★ LE CYCLE SUIVANT : DataRefreshService rappelle charger().
    await svc.chargerMouvementsPersistes();

    final int fraisApres = svc
        .mouvementsPourCourse(cle)
        .where((MouvementCote m) => m.nom == _kNom)
        .length;
    final int anciens = svc
        .mouvementsPourCourse(cle)
        .where((MouvementCote m) => m.nom == 'ANCIEN')
        .length;

    // ignore: avoid_print
    print('[TG86-a1] fraisAvant=$fraisAvant | fraisApres=$fraisApres | '
        'anciens=$anciens | nbRefusees=${svc.nbRefuseesStockage} | '
        'nonPersistes=${svc.clesMouvementsNonPersistees}');

    expect(fraisAvant, 1,
        reason: 'TÉMOIN : le writer de production a bien calculé le mouvement');
    expect(svc.nbRefuseesStockage, greaterThanOrEqualTo(1),
        reason: 'le refus du magasin a bien été rencontré');
    expect(svc.mouvementsNonPersistes, isTrue);
    expect(fraisApres, 1,
        reason: '★ LE DÉFAUT CORRIGÉ : le rechargement du cycle suivant ne '
            'doit PLUS écraser la RAM avec le disque périmé — le mouvement '
            'frais doit survivre');
    expect(anciens, 0,
        reason: 'le contenu périmé du disque ne doit pas être réinjecté');
  });

  test('TG86-a2 — refus puis acceptation : le disque rattrape et l\'écart '
      'RAM/disque disparaît', () async {
    final DateTime depart = DateTime.now().add(const Duration(minutes: 10));
    final String cle = 'R${_kNumR}C${_kNumC}_${_ddmmyyyy(depart)}';
    store.refuser(<String>[
      CoteTrackerService.prefsKeyMouvements,
      'cote_mouvements_live_v1',
    ]);

    final CoteTrackerService svc = CoteTrackerService.instance;
    final ZtReunion reunion = _reunion(depart);
    await http.runWithClient(() async {
      svc.demarrer(<ZtReunion>[reunion]);
      await Future<void>.delayed(const Duration(milliseconds: 80));
      svc.demarrer(<ZtReunion>[reunion]);
      await Future<void>.delayed(const Duration(milliseconds: 80));
    }, () => _client(3.0));
    svc.arreter();
    await _attendreEcritures(svc);
    expect(svc.mouvementsNonPersistes, isTrue);

    // Le support redevient disponible : le cycle suivant RÉÉCRIT la RAM.
    store.accepter(<String>[
      CoteTrackerService.prefsKeyMouvements,
      'cote_mouvements_live_v1',
    ]);
    await svc.chargerMouvementsPersistes();

    // ignore: avoid_print
    print('[TG86-a2] nonPersistesApres=${svc.mouvementsNonPersistes} | '
        'surDisque=${store.contient(CoteTrackerService.prefsKeyMouvements)}');

    expect(svc.mouvementsNonPersistes, isFalse,
        reason: 'le disque porte désormais les mouvements');
    expect(store.contient(CoteTrackerService.prefsKeyMouvements), isTrue);
    expect(
      svc.mouvementsPourCourse(cle).where((MouvementCote m) => m.nom == _kNom),
      isNotEmpty,
    );
  });

  test('TG86-a3 — après un refus, un redémarrage relit le disque sans '
      'fabriquer de mouvement', () async {
    final DateTime depart = DateTime.now().add(const Duration(minutes: 10));
    store.refuser(<String>[
      CoteTrackerService.prefsKeyMouvements,
      'cote_mouvements_live_v1',
    ]);

    final CoteTrackerService svc = CoteTrackerService.instance;
    final ZtReunion reunion = _reunion(depart);
    await http.runWithClient(() async {
      svc.demarrer(<ZtReunion>[reunion]);
      await Future<void>.delayed(const Duration(milliseconds: 80));
      svc.demarrer(<ZtReunion>[reunion]);
      await Future<void>.delayed(const Duration(milliseconds: 80));
    }, () => _client(3.0));
    svc.arreter();
    await _attendreEcritures(svc);

    // Redémarrage réel : caches vidés, cache statique du greffon vidé.
    await svc.viderCachePourResetComplet();
    simulerRedemarrage();
    await svc.chargerMouvementsPersistes();

    final int total = svc.mouvementsPourCourse(
      'R${_kNumR}C${_kNumC}_${_ddmmyyyy(depart)}',
    ).length;

    // ignore: avoid_print
    print('[TG86-a3] totalApresRedemarrage=$total | '
        'surDisque=${store.contient(CoteTrackerService.prefsKeyMouvements)}');

    // Déclaré, non masqué : ce qui n'a pas pu être écrit n'est pas inventé au
    // redémarrage. Aucune donnée fabriquée, aucune exception.
    expect(total, 0);
    expect(store.contient(CoteTrackerService.prefsKeyMouvements), isFalse);
  });
}
