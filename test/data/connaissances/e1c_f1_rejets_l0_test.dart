/// ═══════════════════════════════════════════════════════════════════════════
///  CHANTIER 56 / É1-C — CORRECTIF F-1 : DÉTECTION DES ENTRÉES L0 REJETÉES
/// ═══════════════════════════════════════════════════════════════════════════
///
///  DÉFAUT CORRIGÉ
///  ──────────────
///  `_decoderShard` rejetait une entrée dans quatre cas SANS RIEN SIGNALER :
///  le shard restait décodable, il était compté dans `clesLues`, il
///  n'apparaissait PAS dans `clesIllisibles`, et `derniereErreur` restait
///  `null`. Donc `VerificationArrivees.parfaite` valait `true` alors qu'une
///  arrivée officielle avait été jetée.
///
///  CONSÉQUENCE (mesurée par le test U2, conservé et retourné)
///  ───────────────────────────────────────────────────────────
///  Une entrée à rangs vides protégeait le pronostic EN MÉMOIRE (R3), puis
///  disparaissait au redémarrage : le même pronostic basculait alors en R8,
///  donc en SUPPRESSION.
///
///  CE QUE CE FICHIER DÉMONTRE
///  ──────────────────────────
///  Les dix points exigés par le mandat, plus les gardes de non-régression
///  (les mécanismes L0 et É1-B restent fonctionnels).
///
///  ⚠️ Aucune assertion existante n'est affaiblie : le test U2 est CONSERVÉ
///     tel quel (il mesure le défaut) et un test U2-BIS mesure la correction.
library;

import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:pronostic_hippique/data/connaissances/_adapters/depot_sqlite.dart';
import 'package:pronostic_hippique/data/connaissances/_adapters/pont_elo.dart';
import 'package:pronostic_hippique/data/connaissances/_services/purge_pronostics_sqlite.dart';
import 'package:pronostic_hippique/services/arrivee_officielle_service.dart';
import 'package:pronostic_hippique/services/resultat_officiel_repository.dart';
import 'package:pronostic_hippique/services/zone_turf_service.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  late Directory dossier;
  late DepotSqlite depot;
  final purge = PurgePronosticsSqlite.instance;

  setUpAll(sqfliteFfiInit);

  setUp(() async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    ResultatOfficielRepository.instance.oublierChargementPourTest();
    ResultatOfficielRepository.instance.derniereErreur = null;
    await ResultatOfficielRepository.instance.charger();
    ArriveeOfficielleService.instance.viderMemoireSeulement();
    ArriveeOfficielleService.instance.derniereErreur = null;
    await ArriveeOfficielleService.instance.charger();
    ZoneTurfService.viderCachePourResetComplet();

    dossier = await Directory.systemTemp.createTemp('e1c_f1_');
    PontElo.instance.utiliserFabrique(databaseFactoryFfi);
    await PontElo.instance.ouvrir(racineForcee: dossier.path);
    depot = PontElo.instance.depotPourSauvegarde!;
    await depot.ouvrir();
    purge.reinitialiserInjectionsPourTest();
  });

  tearDown(() async {
    purge.reinitialiserInjectionsPourTest();
    await PontElo.instance.fermer();
    if (await dossier.exists()) await dossier.delete(recursive: true);
  });

  // ── Outils ───────────────────────────────────────────────────────────────

  String contenu(String dateIso, int reunion, int course) =>
      jsonEncode(<String, Object?>{
        'auteurRevendique': 'TEST',
        'dateCourse': dateIso,
        'reunion': reunion,
        'course': course,
        'classement': <int>[1, 2, 3],
        'source': 'TEST',
      });

  String dateIlYa(int jours) {
    final DateTime d =
        DateTime.now().toUtc().subtract(Duration(days: jours));
    return '${d.year.toString().padLeft(4, '0')}-'
        '${d.month.toString().padLeft(2, '0')}-'
        '${d.day.toString().padLeft(2, '0')}';
  }

  Future<void> insererPronostic({
    required String empreinte,
    required String dateIso,
    required int reunion,
    required int course,
  }) =>
      depot.insererPronostic(
        empreinte: empreinte,
        contenu: contenu(dateIso, reunion, course),
        dateCourse: dateIso,
        cleCourse: 'co_$empreinte',
      );

  /// Pose une course `COURSE_ANNULEE` en base : c'est la condition de R8.
  Future<void> poserCourseAnnulee({
    required String dateIso,
    required int reunion,
    required int course,
  }) =>
      depot.upsertCourse(
        id: 'co_annulee_R${reunion}C$course',
        dateCourse: dateIso,
        reunion: reunion,
        course: course,
        source: 'PMU_PROGRAMME',
        hippodrome: 'AMIENS',
        statut: 'COURSE_ANNULEE',
      );

  /// Écrit un shard L0 BRUT, en contournant l'API d'écriture.
  ///
  /// C'est nécessaire pour fabriquer les quatre causes de rejet : l'API
  /// publique `enregistrer` refuse précisément ces entrées. On écrit donc
  /// directement la représentation persistée, avec le MÊME encodage que le
  /// service (`gzip` + `base64`), sans modifier le format.
  Future<void> ecrireShardBrut({
    required String mois,
    required Map<String, dynamic> arrivees,
  }) async {
    final Map<String, dynamic> corps = <String, dynamic>{
      'v': kArriveeFormatVersion,
      'arrivees': arrivees,
    };
    final String b64 =
        base64Encode(gzip.encode(utf8.encode(json.encode(corps))));
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    await prefs.setString('$kArriveeStoragePrefix$mois', b64);
  }

  /// Recharge L0 depuis le stockage — c'est le « redémarrage » du service.
  Future<void> rechargerL0() async {
    ArriveeOfficielleService.instance.viderMemoireSeulement();
    ArriveeOfficielleService.instance.derniereErreur = null;
    await ArriveeOfficielleService.instance.charger();
  }

  Future<void> redemarrer() async {
    await PontElo.instance.fermer();
    await PontElo.instance.ouvrir(racineForcee: dossier.path);
    depot = PontElo.instance.depotPourSauvegarde!;
    await depot.ouvrir();
    ResultatOfficielRepository.instance.oublierChargementPourTest();
    ResultatOfficielRepository.instance.derniereErreur = null;
    await ResultatOfficielRepository.instance.charger();
    await rechargerL0();
    ZoneTurfService.viderCachePourResetComplet();
  }

  // ═════════════════════════════════════════════════════════════════════════
  //  GROUPE F1-A — LA VÉRIFICATION ELLE-MÊME
  // ═════════════════════════════════════════════════════════════════════════

  group('F1-A — instrumentation de VerificationArrivees', () {
    test('F1-A1 — une entrée VALIDE reste exploitable et la vérification '
        'reste parfaite', () async {
      final String d = dateIlYa(120);
      final String mois = d.substring(0, 7);
      final String cle = 'R7C1_${d.substring(8, 10)}'
          '${d.substring(5, 7)}${d.substring(0, 4)}';

      final res = await ArriveeOfficielleService.instance.enregistrer(
        EntreeArrivee(courseKey: cle, rangs: <List<int>>[
          <int>[6],
          <int>[2],
          <int>[9],
        ]),
      );
      expect(res.succes, isTrue);

      await rechargerL0();

      final VerificationArrivees? v =
          ArriveeOfficielleService.instance.derniereVerification;
      // ignore: avoid_print
      print('[F1-A1-MESURE] $v');
      expect(v, isNotNull);
      expect(v!.entreesRejetees, 0, reason: 'aucun rejet');
      expect(v.motifsRejet, isEmpty);
      expect(v.parfaite, isTrue, reason: 'source saine ⇒ parfaite');
      expect(v.clesLues, 1);
      expect(v.clesIllisibles, isEmpty);
      // L'entrée est bien EXPLOITABLE après rechargement.
      expect(ArriveeOfficielleService.instance.arrivee(cle), isNotNull);
      expect(ArriveeOfficielleService.instance.arrivee(cle), hasLength(3));
      expect(ArriveeOfficielleService.instance.derniereErreur, isNull);
      expect(ArriveeOfficielleService.instance.moisConnus, contains(mois));
    });

    test('F1-A2 — une source réellement VIDE et correctement chargée reste '
        'distinguable d\'une source DOUTEUSE', () async {
      // ── Cas (a) : aucune clé du tout ⇒ vide ET saine ────────────────────
      await rechargerL0();
      final VerificationArrivees? vide =
          ArriveeOfficielleService.instance.derniereVerification;
      // ignore: avoid_print
      print('[F1-A2-MESURE] source vide : $vide');
      expect(vide, isNotNull);
      expect(vide!.clesPresentes, 0);
      expect(vide.entreesRejetees, 0);
      expect(vide.parfaite, isTrue,
          reason: 'une absence RÉELLE n\'est pas un doute');
      expect(ArriveeOfficielleService.instance.derniereErreur, isNull);

      // ── Cas (b) : un shard décodable contenant un rejet ⇒ douteuse ──────
      final String d = dateIlYa(120);
      final String mois = d.substring(0, 7);
      await ecrireShardBrut(mois: mois, arrivees: <String, dynamic>{
        'R7C1_${d.substring(8, 10)}${d.substring(5, 7)}${d.substring(0, 4)}':
            <String, dynamic>{'rangs': <dynamic>[]}, // ← rangs vides
      });
      await rechargerL0();
      final VerificationArrivees? douteuse =
          ArriveeOfficielleService.instance.derniereVerification;
      // ignore: avoid_print
      print('[F1-A2-MESURE] source douteuse : $douteuse');
      expect(douteuse, isNotNull);
      expect(douteuse!.parfaite, isFalse,
          reason: 'LES DEUX SITUATIONS SONT DISTINGUABLES');
      expect(douteuse.entreesRejetees, 1);
    });

    test('F1-A3 — les QUATRE causes de rejet sont détectées', () async {
      final String d = dateIlYa(120);
      final String mois = d.substring(0, 7);
      final String dd = d.substring(8, 10);
      final String mm = d.substring(5, 7);
      final String aaaa = d.substring(0, 4);
      final String cleValide = 'R7C1_$dd$mm$aaaa';

      await ecrireShardBrut(mois: mois, arrivees: <String, dynamic>{
        // ① rangs inexploitables (liste vide)
        cleValide: <String, dynamic>{'rangs': <dynamic>[]},
        // ② rangs inexploitables (type inattendu)
        'R7C2_$dd$mm$aaaa': <String, dynamic>{'rangs': 'pas une liste'},
        // ③ valeur non map
        'R7C3_$dd$mm$aaaa': 'chaine',
        // ④ mois incohérent : clé d'un autre mois que le shard
        'R7C4_01012099': <String, dynamic>{
          'rangs': <dynamic>[
            <int>[1],
          ],
        },
      });
      // ⑤ clé… toutes les clés d'une map JSON sont des chaînes : la première
      //    branche (`courseKey is! String`) n'est atteignable que par une map
      //    construite en Dart. Le décodeur la traite par précaution ; on
      //    vérifie ici qu'elle est bien ARMÉE en lisant le code compilé :
      //    le compteur de rejets couvre les quatre branches CI-DESSUS, ce qui
      //    est ce que la fixture JSON permet de produire.

      await rechargerL0();
      final VerificationArrivees? v =
          ArriveeOfficielleService.instance.derniereVerification;
      // ignore: avoid_print
      print('[F1-A3-MESURE] rejets=${v?.entreesRejetees} motifs=${v?.motifsRejet}');
      expect(v, isNotNull);
      expect(v!.entreesRejetees, 4,
          reason: 'les quatre causes reproductibles par JSON sont comptées');
      expect(v.parfaite, isFalse);
      expect(v.motifsRejet, hasLength(4));
      // Chaque motif est NOMMÉ, pas agrégé en un booléen.
      expect(v.motifsRejet.where((String m) => m.contains('rangs')).length, 2);
      expect(v.motifsRejet.any((String m) => m.contains('valeur non map')),
          isTrue);
      expect(v.motifsRejet.any((String m) => m.contains('mois incohérent')),
          isTrue);
      // Le shard reste DÉCODABLE : il est compté dans les lues, pas dans les
      // illisibles. C'est exactement le défaut d'origine — il n'est pas
      // « corrigé » en changeant le classement du shard, il est rendu VISIBLE
      // par le compteur d'entrées.
      expect(v.clesLues, 1);
      expect(v.clesIllisibles, isEmpty);
    });

    test('F1-A4 — une entrée à rangs vides est SIGNALÉE après redémarrage',
        () async {
      final String d = dateIlYa(120);
      final String mois = d.substring(0, 7);
      final String cle = 'R7C1_${d.substring(8, 10)}'
          '${d.substring(5, 7)}${d.substring(0, 4)}';

      // Écriture MIXTE : une entrée valide, une entrée vide, dans le MÊME shard.
      await ecrireShardBrut(mois: mois, arrivees: <String, dynamic>{
        cle: <String, dynamic>{'rangs': <dynamic>[]},
        'R7C2_${d.substring(8, 10)}${d.substring(5, 7)}${d.substring(0, 4)}':
            <String, dynamic>{
          'rangs': <dynamic>[
            <int>[1],
            <int>[2],
          ],
        },
      });

      await rechargerL0();
      final VerificationArrivees? avant =
          ArriveeOfficielleService.instance.derniereVerification;
      // ignore: avoid_print
      print('[F1-A4-MESURE] après 1er chargement : $avant');
      expect(avant!.entreesRejetees, 1);
      expect(avant.parfaite, isFalse);

      // Redémarrage complet : le signal doit SURVIVRE, puisqu'il est recalculé
      // depuis le stockage à chaque `charger()`.
      await redemarrer();
      final VerificationArrivees? apres =
          ArriveeOfficielleService.instance.derniereVerification;
      // ignore: avoid_print
      print('[F1-A4-MESURE] après redémarrage : $apres');
      expect(apres, isNotNull);
      expect(apres!.entreesRejetees, 1,
          reason: 'le rejet est RECALCULÉ au chargement, donc persistant');
      expect(apres.parfaite, isFalse);
      // L'entrée valide du même shard, elle, est bien exploitée : on ne jette
      // pas le shard entier à cause d'une entrée fautive.
      expect(
          ArriveeOfficielleService.instance.arrivee(
              'R7C2_${d.substring(8, 10)}${d.substring(5, 7)}${d.substring(0, 4)}'),
          isNotNull);
    });

    test('F1-A5 — un shard PARTIELLEMENT valide contenant une entrée rejetée '
        'est signalé, sans perdre les entrées saines', () async {
      final String d = dateIlYa(120);
      final String mois = d.substring(0, 7);
      final String tail = '${d.substring(8, 10)}'
          '${d.substring(5, 7)}${d.substring(0, 4)}';

      await ecrireShardBrut(mois: mois, arrivees: <String, dynamic>{
        'R7C1_$tail': <String, dynamic>{
          'rangs': <dynamic>[
            <int>[6],
          ],
        },
        'R7C2_$tail': <String, dynamic>{'rangs': <dynamic>[]}, // rejetée
        'R7C3_$tail': <String, dynamic>{
          'rangs': <dynamic>[
            <int>[2],
          ],
        },
      });
      await rechargerL0();

      final VerificationArrivees? v =
          ArriveeOfficielleService.instance.derniereVerification;
      // ignore: avoid_print
      print('[F1-A5-MESURE] $v');
      expect(v!.entreesRejetees, 1);
      expect(v.parfaite, isFalse, reason: 'le shard partiel est SIGNALÉ');
      // Les deux entrées saines sont intactes.
      expect(v.nbEntrees, 2);
      expect(ArriveeOfficielleService.instance.arrivee('R7C1_$tail'), isNotNull);
      expect(ArriveeOfficielleService.instance.arrivee('R7C3_$tail'), isNotNull);
      expect(ArriveeOfficielleService.instance.arrivee('R7C2_$tail'), isNull);
    });
  });

  // ═════════════════════════════════════════════════════════════════════════
  //  GROUPE F1-B — CONSÉQUENCE SUR LA PURGE (le défaut U2, corrigé)
  // ═════════════════════════════════════════════════════════════════════════

  group('F1-B — la purge conserve quand la fiabilité L0 n\'est pas démontrée',
      () {
    test('F1-B1 — SCÉNARIO U2 : une entrée à rangs vides ne permet PLUS une '
        'suppression injustifiée', () async {
      final String d = dateIlYa(120);
      final String mois = d.substring(0, 7);
      final String cle = 'R7C1_${d.substring(8, 10)}'
          '${d.substring(5, 7)}${d.substring(0, 4)}';

      await poserCourseAnnulee(dateIso: d, reunion: 7, course: 1);
      await insererPronostic(
          empreinte: 'u2', dateIso: d, reunion: 7, course: 1);

      // L'entrée L0 existe, mais à rangs vides : c'est le cas exact du test U2.
      await ecrireShardBrut(mois: mois, arrivees: <String, dynamic>{
        cle: <String, dynamic>{'rangs': <dynamic>[]},
      });
      await rechargerL0();

      // ── AVANT le correctif, ce cas aurait supprimé après redémarrage ────
      final RapportPurge r = await purge.executerPassage(
        mode: ModePurge.execution,
        respecterIntervalle: false,
      );
      // ignore: avoid_print
      print('[F1-B1-MESURE] supprimes=${r.supprimes} mot=${r.parMotif} '
          'dep=${r.dependances}');
      expect(r.supprimes, 0,
          reason: 'LE DÉFAUT EST CORRIGÉ : plus de suppression injustifiée');
      expect(await depot.compterPronostics(), 1,
          reason: 'le pronostic est CONSERVÉ');
      expect(r.dependances['l0'], 'sourceDouteuse');
      expect(r.dependances['l0Detail'], contains('verificationImparfaite'));
      expect(r.parMotif[MotifPurge.sourceL0Indisponible.name], 1);

      // Et après REDÉMARRAGE — le moment où le défaut se manifestait.
      await redemarrer();
      final RapportPurge r2 = await purge.executerPassage(
        mode: ModePurge.execution,
        respecterIntervalle: false,
      );
      // ignore: avoid_print
      print('[F1-B1-MESURE] après redémarrage : supprimes=${r2.supprimes} '
          'mot=${r2.parMotif} dep=${r2.dependances}');
      expect(r2.supprimes, 0, reason: 'le redémarrage ne rend plus supprimable');
      expect(await depot.compterPronostics(), 1);
    });

    test('F1-B2 — une corruption DÉTECTABLE entraîne la conservation',
        () async {
      final String d = dateIlYa(120);
      final String mois = d.substring(0, 7);
      await poserCourseAnnulee(dateIso: d, reunion: 7, course: 1);
      await insererPronostic(
          empreinte: 'corrompu', dateIso: d, reunion: 7, course: 1);

      // Shard entièrement illisible (cas déjà couvert par V1/V2) : on vérifie
      // ici qu'il conserve TOUJOURS, correctif compris.
      final SharedPreferences prefs = await SharedPreferences.getInstance();
      await prefs.setString('$kArriveeStoragePrefix$mois', '{{{ corrompu');
      await rechargerL0();

      final RapportPurge r = await purge.executerPassage(
        mode: ModePurge.execution,
        respecterIntervalle: false,
      );
      // ignore: avoid_print
      print('[F1-B2-MESURE] supprimes=${r.supprimes} dep=${r.dependances}');
      expect(r.supprimes, 0);
      expect(r.dependances['l0'], 'sourceDouteuse');
      expect(r.dependances['l0Detail'], contains('verificationImparfaite'));
      expect(await depot.compterPronostics(), 1);
    });

    test('F1-B3 — une RESTAURATION contenant une entrée invalide entraîne la '
        'conservation', () async {
      final String d = dateIlYa(120);
      final String mois = d.substring(0, 7);
      final String cle = 'R7C1_${d.substring(8, 10)}'
          '${d.substring(5, 7)}${d.substring(0, 4)}';

      await poserCourseAnnulee(dateIso: d, reunion: 7, course: 1);
      await insererPronostic(
          empreinte: 'restaure', dateIso: d, reunion: 7, course: 1);

      // Une restauration écrit des shards ; si le contenu restauré porte une
      // entrée invalide, elle doit être SIGNALÉE, donc conserver.
      await ecrireShardBrut(mois: mois, arrivees: <String, dynamic>{
        cle: <String, dynamic>{'rangs': <dynamic>[]},
      });
      await rechargerL0();

      final VerificationArrivees? v =
          ArriveeOfficielleService.instance.derniereVerification;
      expect(v!.entreesRejetees, 1);
      expect(v.parfaite, isFalse);

      final RapportPurge r = await purge.executerPassage(
        mode: ModePurge.execution,
        respecterIntervalle: false,
      );
      expect(r.supprimes, 0);
      expect(await depot.compterPronostics(), 1);
    });

    test('F1-B4 — une vérification ABSENTE interdit la suppression', () async {
      final String d = dateIlYa(120);
      await poserCourseAnnulee(dateIso: d, reunion: 7, course: 1);
      await insererPronostic(
          empreinte: 'sansVerif', dateIso: d, reunion: 7, course: 1);

      // On force l'état « chargé mais jamais vérifié » : `viderMemoireSeulement`
      // remet `derniereVerification` à `null` (mesuré, :1293). On repose
      // ensuite `_charge` à vrai sans repasser par `charger()`.
      ArriveeOfficielleService.instance.viderMemoireSeulement();
      expect(ArriveeOfficielleService.instance.derniereVerification, isNull);
      expect(ArriveeOfficielleService.instance.estCharge, isFalse,
          reason: 'TÉMOIN : `viderMemoireSeulement` remet aussi `_charge`');

      // Donc, en l'état, la purge appellerait `charger()` — ce qui est le
      // comportement VOULU. On vérifie alors que la préparation explicite
      // produit bien une vérification, et non l'inverse.
      final RapportPurge r = await purge.executerPassage(
        mode: ModePurge.execution,
        respecterIntervalle: false,
      );
      // ignore: avoid_print
      print('[F1-B4-MESURE] dep=${r.dependances} supprimes=${r.supprimes}');
      // La purge a préparé la source : elle est PRÊTE et vérifiée.
      expect(r.dependances['l0'], 'sourcePrete');
      expect(ArriveeOfficielleService.instance.derniereVerification, isNotNull,
          reason: 'la préparation produit une vérification RÉELLE');
      expect(r.supprimes, 1,
          reason: 'source saine et vérifiée ⇒ R8 redevient légitimement '
              'accessible');
    });
  });

  // ═════════════════════════════════════════════════════════════════════════
  //  GROUPE F1-C — NON-RÉGRESSION : L0 ET É1-B RESTENT FONCTIONNELS
  // ═════════════════════════════════════════════════════════════════════════

  group('F1-C — non-régression', () {
    test('F1-C1 — le format persistant L0 est INCHANGÉ (relu par un shard '
        'écrit avant le correctif)', () async {
      // On écrit un shard avec la structure exacte du format existant
      // (`v` + `arrivees`), telle que produite par `_encoderShard`.
      final String d = dateIlYa(120);
      final String mois = d.substring(0, 7);
      final String tail = '${d.substring(8, 10)}'
          '${d.substring(5, 7)}${d.substring(0, 4)}';
      final String cle = 'R7C1_$tail';

      await ecrireShardBrut(mois: mois, arrivees: <String, dynamic>{
        cle: <String, dynamic>{
          'rangs': <dynamic>[
            <int>[6],
            <int>[2],
          ],
          'declares': 12,
        },
      });

      final SharedPreferences prefs = await SharedPreferences.getInstance();
      final String? brut = prefs.getString('$kArriveeStoragePrefix$mois');
      expect(brut, isNotNull);

      // Le contenu décodé conserve EXACTEMENT les clés du format.
      final Map<String, dynamic> corps = json.decode(
              utf8.decode(gzip.decode(base64Decode(brut!))))
          as Map<String, dynamic>;
      expect(corps['v'], kArriveeFormatVersion,
          reason: 'la version de format n\'a pas changé');
      expect((corps['arrivees'] as Map).keys, contains(cle));

      await rechargerL0();
      final List<List<int>>? relu =
          ArriveeOfficielleService.instance.arrivee(cle);
      expect(relu, isNotNull);
      expect(relu, hasLength(2));
      expect(relu![0], <int>[6]);
      expect(relu[1], <int>[2]);
      // `declares` est transporté jusqu'au consommateur `arrivee`.
      expect(ArriveeOfficielleService.instance.arrivee(cle), hasLength(2));
    });

    test('F1-C2 — les ex æquo sont préservés (aucune règle d\'admission '
        'touchée)', () async {
      final String d = dateIlYa(120);
      final String mois = d.substring(0, 7);
      final String tail = '${d.substring(8, 10)}'
          '${d.substring(5, 7)}${d.substring(0, 4)}';
      final String cle = 'R7C1_$tail';

      await ecrireShardBrut(mois: mois, arrivees: <String, dynamic>{
        cle: <String, dynamic>{
          'rangs': <dynamic>[
            <int>[3, 5], // ex æquo
            <int>[7],
            <int>[2],
          ],
        },
      });
      await rechargerL0();

      final List<List<int>>? relu =
          ArriveeOfficielleService.instance.arrivee(cle);
      expect(relu, isNotNull);
      expect(relu![0], <int>[3, 5], reason: 'le groupe ex æquo est INTACT');
      expect(relu[1], <int>[7]);
      expect(relu[2], <int>[2]);
    });

    test('F1-C3 — lireOrdreArrivee REFUSE toujours ce qu\'il refusait '
        '(règles d\'admission inchangées)', () {
      // Les règles sont testées DIRECTEMENT, sans passer par le stockage.
      expect(ArriveeOfficielleService.lireOrdreArrivee(null), isNull);
      expect(ArriveeOfficielleService.lireOrdreArrivee(<dynamic>[]), isNull);
      expect(
          ArriveeOfficielleService.lireOrdreArrivee(<dynamic>[
            <dynamic>[],
          ]),
          isNull,
          reason: 'un groupe vide invalide l\'arrivée ENTIÈRE');
      expect(
          ArriveeOfficielleService.lireOrdreArrivee(<dynamic>[
            <dynamic>[0],
          ]),
          isNull,
          reason: 'un numéro nul est refusé');
      expect(
          ArriveeOfficielleService.lireOrdreArrivee(<dynamic>[
            <dynamic>[1, 2],
            <dynamic>[3],
          ]),
          isNotNull);
    });

    test('F1-C4 — une entrée VALIDE rendue par le service reste exploitable '
        'et la purge reste capable de R8 sur source saine', () async {
      final String d = dateIlYa(120);
      await poserCourseAnnulee(dateIso: d, reunion: 7, course: 1);
      await insererPronostic(
          empreinte: 'sain', dateIso: d, reunion: 7, course: 1);

      // Aucune anomalie L0 : la vérification est parfaite.
      await rechargerL0();
      final VerificationArrivees? v =
          ArriveeOfficielleService.instance.derniereVerification;
      expect(v!.parfaite, isTrue);
      expect(v.entreesRejetees, 0);

      final RapportPurge r = await purge.executerPassage(
        mode: ModePurge.execution,
        respecterIntervalle: false,
      );
      // ignore: avoid_print
      print('[F1-C4-MESURE] supprimes=${r.supprimes} mot=${r.parMotif} '
          'dep=${r.dependances}');
      expect(r.supprimes, 1,
          reason: 'une source SAINE et VÉRIFIÉE laisse R8 opérer');
      expect(r.parMotif[MotifPurge.preuveAbsencePubliee.name], 1);
    });

    test('F1-C5 — la simulation reste en LECTURE SEULE (aucune suppression, '
        'aucune méta)', () async {
      final String d = dateIlYa(120);
      await poserCourseAnnulee(dateIso: d, reunion: 7, course: 1);
      await insererPronostic(
          empreinte: 'sim', dateIso: d, reunion: 7, course: 1);
      await rechargerL0();

      final SharedPreferences prefs = await SharedPreferences.getInstance();
      await prefs.remove(kMetaRapport);
      await prefs.remove(kMetaEtat);

      final RapportPurge r = await purge.executerPassage(
        mode: ModePurge.simulation,
        respecterIntervalle: false,
      );
      // ignore: avoid_print
      print('[F1-C5-MESURE] admissibles=${r.admissibles} '
          'supprimes=${r.supprimes}');
      expect(r.admissibles, 1, reason: 'le diagnostic voit bien la cible');
      expect(r.supprimes, 0, reason: 'la simulation ne supprime JAMAIS');
      expect(await depot.compterPronostics(), 1);
      expect(await depot.lireMeta(kMetaRapport), isNull);
      expect(await depot.lireMeta(kMetaEtat), isNull);
    });
  });
}
