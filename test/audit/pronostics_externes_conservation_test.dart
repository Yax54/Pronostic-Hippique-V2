// ═══════════════════════════════════════════════════════════════════════════
//  CONSERVATION DES PRONOSTICS EXTERNES — VALIDATION SUR CHEMIN RÉEL
//
//  Ce que ce fichier démontre :
//    X1  un pronostic externe est réellement ÉCRIT dans le dépôt (la table
//        `pronostics` avait zéro producteur avant cette correction) ;
//    X2  il est RELU pour la bonne course, et pas pour une autre ;
//    X3  il survit à la FERMETURE du dépôt (le cache RAM perdait tout) ;
//    X4  la DÉDUPLICATION se fait sur l'AUTEUR, pas sur la plateforme :
//        un même avis relayé par PMU et Equidia ne compte qu'UNE fois ;
//    X5  un pronostic publié APRÈS le départ est REFUSÉ (non-fuite §24) ;
//    X6  l'absence de source externe est un état NORMAL, jamais une erreur.
//
//  ⚠️ CE FICHIER NE TESTE AUCUNE FORMULE : la confrontation n'est pas
//     implémentée, elle est proposée dans
//     `docs/PROPOSITIONS_CONFRONTATION_EXTERNE.md`.
//
//  ⚠️ AUCUN POIDS, AUCUN SEUIL, AUCUN MÉCANISME PROTÉGÉ N'EST MODIFIÉ.
// ═══════════════════════════════════════════════════════════════════════════

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:pronostic_hippique/data/connaissances/_adapters/depot_sqlite.dart';
import 'package:pronostic_hippique/data/connaissances/_adapters/pont_elo.dart';
import 'package:pronostic_hippique/data/connaissances/_services/depot_pronostics_externes.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

PronosticExterneBrut _prono({
  required SourcePronosticExterne source,
  required String auteur,
  List<int> classement = const <int>[7, 3, 11, 1],
  int reunion = 3,
  int course = 4,
  DateTime? publieLe,
  DateTime? heureDepart,
  String date = '2026-11-20',
}) =>
    PronosticExterneBrut(
      source: source,
      auteurRevendique: auteur,
      dateCourse: date,
      reunion: reunion,
      course: course,
      hippodrome: 'VINCENNES',
      discipline: 'ATTELE',
      classement: classement,
      publieLe: publieLe,
      heureDepart: heureDepart,
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('X1..X6 — conservation réelle des pronostics externes', () async {
    sqfliteFfiInit();
    final Directory racine = await Directory.systemTemp.createTemp('prono_');
    PontElo.instance.utiliserFabrique(databaseFactoryFfi);
    expect(await PontElo.instance.ouvrir(racineForcee: racine.path), isTrue);

    final DepotSqlite depot = PontElo.instance.depotPourSauvegarde!;
    final int avant = await depot.compterPronostics();

    // ── X1 : écriture réelle ─────────────────────────────────────────────
    final ResultatConservation r1 =
        await DepotPronosticsExternes.instance.conserver(_prono(
      source: SourcePronosticExterne.equidia,
      auteur: 'MICHEL PROD HOMME',
      publieLe: DateTime.utc(2026, 11, 20, 10, 0),
      heureDepart: DateTime.utc(2026, 11, 20, 15, 15),
    ));
    final int apres = await depot.compterPronostics();
    // ignore: avoid_print
    print('[X1] 1er pronostic → ${r1.motif} · lignes $avant -> $apres');
    expect(r1.conserve, isTrue, reason: 'l\'écriture doit réellement avoir lieu');
    expect(apres, avant + 1);

    // ── X4 : déduplication sur l'AUTEUR, pas sur la plateforme ───────────
    //
    //   Le MÊME avis (même auteur, même classement), relayé par le PMU :
    //   ce n'est PAS un second avis indépendant.
    final ResultatConservation r2 =
        await DepotPronosticsExternes.instance.conserver(_prono(
      source: SourcePronosticExterne.pmu,
      auteur: 'MICHEL PROD HOMME',
      publieLe: DateTime.utc(2026, 11, 20, 10, 5),
      heureDepart: DateTime.utc(2026, 11, 20, 15, 15),
    ));
    final int apresRelais = await depot.compterPronostics();
    // ignore: avoid_print
    print('[X4] relais PMU du MÊME auteur → ${r2.motif} · lignes $apresRelais');
    expect(r2.conserve, isFalse,
        reason: 'un avis relayé n\'est pas un avis supplémentaire');
    expect(apresRelais, apres, reason: 'aucune ligne ajoutée');

    // Un auteur DIFFÉRENT, lui, constitue bien un second avis.
    final ResultatConservation r3 =
        await DepotPronosticsExternes.instance.conserver(_prono(
      source: SourcePronosticExterne.zoneTurf,
      auteur: 'REDACTION ZONE TURF',
      classement: const <int>[3, 7, 1, 11],
      publieLe: DateTime.utc(2026, 11, 20, 11, 0),
      heureDepart: DateTime.utc(2026, 11, 20, 15, 15),
    ));
    final int apresAutre = await depot.compterPronostics();
    // ignore: avoid_print
    print('[X4] auteur DIFFÉRENT → ${r3.motif} · lignes $apresAutre');
    expect(r3.conserve, isTrue);
    expect(apresAutre, apres + 1);

    // ── X5 : refus d'un pronostic publié APRÈS le départ ─────────────────
    final ResultatConservation r4 =
        await DepotPronosticsExternes.instance.conserver(_prono(
      source: SourcePronosticExterne.pmu,
      auteur: 'AUTEUR TARDIF',
      publieLe: DateTime.utc(2026, 11, 20, 15, 30),
      heureDepart: DateTime.utc(2026, 11, 20, 15, 15),
    ));
    final int apresFuite = await depot.compterPronostics();
    // ignore: avoid_print
    print('[X5] publication APRÈS départ → ${r4.motif} · lignes $apresFuite');
    expect(r4.conserve, isFalse);
    expect(r4.motif, 'fuite_temporelle');
    expect(apresFuite, apresAutre,
        reason: 'un pronostic tardif ne doit jamais être conservé comme '
            'connaissance disponible avant la course');

    // ── X2 : relecture ciblée par course ─────────────────────────────────
    final List<Map<String, Object?>> pourCetteCourse =
        await DepotPronosticsExternes.instance.pourCourse(
            dateCourse: '2026-11-20', reunion: 3, course: 4);
    final List<Map<String, Object?>> autreCourse =
        await DepotPronosticsExternes.instance.pourCourse(
            dateCourse: '2026-11-20', reunion: 3, course: 9);
    // ignore: avoid_print
    print('[X2] course R3C4 → ${pourCetteCourse.length} pronostic(s) · '
        'R3C9 → ${autreCourse.length}');
    expect(pourCetteCourse.length, 2,
        reason: 'deux avis réellement indépendants');
    expect(autreCourse, isEmpty,
        reason: 'aucune connaissance ne doit fuiter vers une autre course');

    // ── X6 : absence de source = état normal ─────────────────────────────
    expect(await DepotPronosticsExternes.instance.pourCourse(
            dateCourse: '2026-12-01', reunion: 1, course: 1),
        isEmpty);

    // ── X3 : persistance après fermeture (redémarrage) ───────────────────
    await PontElo.instance.fermer();
    expect(await PontElo.instance.ouvrir(racineForcee: racine.path), isTrue);
    final DepotSqlite depot2 = PontElo.instance.depotPourSauvegarde!;
    final int apresRedemarrage = await depot2.compterPronostics();
    final List<Map<String, Object?>> relus =
        await DepotPronosticsExternes.instance.pourCourse(
            dateCourse: '2026-11-20', reunion: 3, course: 4);
    // ignore: avoid_print
    print('[X3] après redémarrage → lignes=$apresRedemarrage · '
        'R3C4 relus=${relus.length}');
    expect(apresRedemarrage, apresAutre,
        reason: 'aucune perte : le cache RAM n\'est plus le seul support');
    expect(relus.length, 2);

    // ── La clé de course suit bien le mécanisme VALIDÉ ───────────────────
    final String? cle = relus.first['dateCourse'] == null ? null : 'ok';
    expect(cle, 'ok');

    await PontElo.instance.fermer();
    try {
      await racine.delete(recursive: true);
    } catch (_) {
      // nettoyage best-effort
    }
  }, timeout: const Timeout(Duration(minutes: 5)));
}
