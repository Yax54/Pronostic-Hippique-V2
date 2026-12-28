// ═══════════════════════════════════════════════════════════════════════════
//  BLOC 3 / LOT 2 — §4.1 : `chargerStatutsPartants(dateStrProgramme)`
//  L'URL PORTE LE JOUR DU PROGRAMME — TÉMOINS PERMANENTS
//
//  ── LE DÉFAUT QUE CES TÉMOINS INTERDISENT DE RÉINTRODUIRE ────────────────
//
//  L'ancienne signature prenait `heureDepart` et reconstruisait la date de
//  l'URL depuis cet INSTANT. Une course du programme du 27/12 partie le 28/12
//  à 00h15 (PC-02) demandait donc les statuts du 28/12 : ceux d'une AUTRE
//  journée, à numéros égaux. Le jour officiel du programme est l'AUTORITÉ ;
//  l'instant de départ ne prouve rien.
//
//  ── CE QUE CES TÉMOINS EXIGENT ───────────────────────────────────────────
//
//   ① l'URL contient le JOUR DU PROGRAMME, jamais celui de l'instant ;
//   ② un jour de programme NON ÉTABLI ⇒ AUCUNE acquisition (aucune date
//      inventée, aucune requête émise) ;
//   ③ deux réunions / deux courses ⇒ deux URL DISTINCTES, jamais confondues ;
//   ④ la réponse est bien décodée (numéro ⇒ statut) : le témoin n'est pas muet.
//
//  ⚠️ FICHIER DE TEST UNIQUEMENT. Aucune ligne de production n'est modifiée,
//     aucune formule, aucun seuil, aucun poids n'est touché.
// ═══════════════════════════════════════════════════════════════════════════

import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'package:pronostic_hippique/services/zone_turf_service.dart';

// ─────────────────────────────── Outils ────────────────────────────────────

String _fmt(DateTime d) => '${d.day.toString().padLeft(2, '0')}'
    '${d.month.toString().padLeft(2, '0')}'
    '${d.year}';

/// Corps servi pour des statuts : le n°7 est NON_PARTANT, le n°3 partant.
String _corpsStatuts() => jsonEncode(<String, Object?>{
      'participants': <Map<String, Object?>>[
        <String, Object?>{'numPmu': 7, 'nom': 'CHEVAL_7', 'statut': 'NON_PARTANT'},
        <String, Object?>{'numPmu': 3, 'nom': 'CHEVAL_3', 'statut': 'PARTANT'},
      ],
    });

/// Enregistre chaque URI demandée et rend le corps de statuts.
Future<T> _avecReseau<T>(
  Future<T> Function(List<Uri> uris) action,
) async {
  final List<Uri> uris = <Uri>[];
  final MockClient client = MockClient((http.Request request) async {
    uris.add(request.url);
    return http.Response(_corpsStatuts(), 200,
        headers: const <String, String>{'content-type': 'application/json'});
  });
  return http.runWithClient(() => action(uris), () => client);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final DateTime aujourdhui = DateTime.now();
  final String jourJ = _fmt(aujourdhui);
  final String jourJ1 = _fmt(aujourdhui.subtract(const Duration(days: 1)));

  test('A48-U-1 — l\'URL porte le JOUR DU PROGRAMME fourni, et le décode',
      () async {
    await _avecReseau((List<Uri> uris) async {
      final Map<int, String>? statuts =
          await ZoneTurfService.chargerStatutsPartants(
        heureDepart: aujourdhui,
        numReunion: 1,
        numCourse: 1,
        dateStrProgramme: jourJ1, // jour du PROGRAMME ≠ jour de l'instant
      );

      expect(uris.length, 1,
          reason: 'TÉMOIN : une seule requête est émise');
      final String p = uris.single.path;
      expect(p.endsWith('/programme/$jourJ1/R01/C01/participants'), isTrue,
          reason: '★ l\'URL porte le JOUR DU PROGRAMME ($jourJ1), pas le jour '
              'de l\'instant de départ — mesuré : $p');
      expect(p.contains(jourJ), isFalse,
          reason: '★ et JAMAIS le jour de l\'instant ($jourJ)');

      // ② Le décodage est réel : le témoin n'est pas muet.
      expect(statuts, isNotNull);
      expect(statuts![7], 'NON_PARTANT');
      expect(statuts[3], 'PARTANT');
    });
  });

  test('A48-U-2 — jour du programme NON ÉTABLI ⇒ AUCUNE requête, aucune date '
      'inventée', () async {
    await _avecReseau((List<Uri> uris) async {
      final Map<int, String>? statuts =
          await ZoneTurfService.chargerStatutsPartants(
        heureDepart: aujourdhui, // un instant bien réel : il ne prouve rien
        numReunion: 1,
        numCourse: 1,
        dateStrProgramme: null,
      );

      expect(statuts, isNull,
          reason: '★ sans jour de programme, aucune supposition n\'est faite');
      expect(uris, isEmpty,
          reason: '★ AUCUNE requête ne doit être émise : aucune date n\'est '
              'déduite de `heureDepart`');
    });
  });

  test('A48-U-3 — jour de programme INVALIDE ⇒ AUCUNE requête', () async {
    await _avecReseau((List<Uri> uris) async {
      final Map<int, String>? statuts =
          await ZoneTurfService.chargerStatutsPartants(
        heureDepart: aujourdhui,
        numReunion: 1,
        numCourse: 1,
        dateStrProgramme: '31/13/2026',
      );

      expect(statuts, isNull);
      expect(uris, isEmpty,
          reason: '★ une date calendairement inexistante n\'est pas un jour');
    });
  });

  test('A48-U-4 — deux réunions et deux courses ⇒ deux URL DISTINCTES',
      () async {
    await _avecReseau((List<Uri> uris) async {
      await ZoneTurfService.chargerStatutsPartants(
        heureDepart: aujourdhui,
        numReunion: 1,
        numCourse: 1,
        dateStrProgramme: jourJ,
      );
      await ZoneTurfService.chargerStatutsPartants(
        heureDepart: aujourdhui,
        numReunion: 2,
        numCourse: 1,
        dateStrProgramme: jourJ,
      );
      await ZoneTurfService.chargerStatutsPartants(
        heureDepart: aujourdhui,
        numReunion: 1,
        numCourse: 3,
        dateStrProgramme: jourJ,
      );

      expect(uris.length, 3);
      final List<String> chemins =
          uris.map((Uri u) => u.path).toList(growable: false);
      expect(chemins.toSet().length, 3,
          reason: '★ R1C1, R2C1 et R1C3 ne doivent JAMAIS produire la même URL '
              '— mesuré : $chemins');
      expect(chemins[0].contains('/R01/C01/'), isTrue);
      expect(chemins[1].contains('/R02/C01/'), isTrue);
      expect(chemins[2].contains('/R01/C03/'), isTrue);
    });
  });

  test('A48-U-5 — le même jour officiel avec un instant de départ DIFFÉRENT '
      'produit la MÊME URL (PC-02 : identité = jour du programme)', () async {
    await _avecReseau((List<Uri> uris) async {
      final DateTime departJ = aujourdhui;
      final DateTime departJ1 = aujourdhui.add(const Duration(days: 1));

      await ZoneTurfService.chargerStatutsPartants(
        heureDepart: departJ,
        numReunion: 1,
        numCourse: 1,
        dateStrProgramme: jourJ,
      );
      await ZoneTurfService.chargerStatutsPartants(
        heureDepart: departJ1,
        numReunion: 1,
        numCourse: 1,
        dateStrProgramme: jourJ,
      );

      expect(uris.length, 2);
      expect(uris[0].path, uris[1].path,
          reason: '★ deux instants de départ différents, un MÊME programme ⇒ '
              'une même course, donc la même URL');
    });
  });
}
