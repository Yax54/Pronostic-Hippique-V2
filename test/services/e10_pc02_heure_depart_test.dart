// É10 renforcée — PC-02 (NA-02) : l'heure de départ est l'instant fourni par
// la source, jamais « date du programme + heure locale ».
//
// Ce fichier est joué sous plusieurs fuseaux (variable TZ) : Europe/Paris,
// Indian/Reunion, Asia/Tokyo, Asia/Kolkata (décalage non entier), UTC.
import 'package:flutter_test/flutter_test.dart';
import 'package:pronostic_hippique/models/zt_models.dart';

ZtCourse course({required int? ms, required String dateStr}) {
  final DateTime? local =
      ms == null ? null : DateTime.fromMillisecondsSinceEpoch(ms);
  final String heure = local == null
      ? '13:50'
      : '${local.hour.toString().padLeft(2, '0')}:'
          '${local.minute.toString().padLeft(2, '0')}';
  return ZtCourse(
      numCourse: 6, anchor: 'R9C6', nom: 't', heure: heure, distance: '1200m',
      prix: '0', type: 'Plat', piste: '', categorie: '', isQuinte: false,
      pronosticZt: const <int>[], partants: const <ZtPartant>[],
      dateStr: dateStr, departEpochMs: ms);
}

void main() {
  // ignore: avoid_print
  print('MES|fuseau=${DateTime.now().timeZoneName} '
      'décalage=${DateTime.now().timeZoneOffset}');

  // Instants réels, indépendants du fuseau de l'appareil.
  final Map<String, (int, String)> cas = <String, (int, String)>{
    // R9C6 Maroñas, programme du 15/11, départ 23:00 UTC (00:00 le 16 à Paris).
    'apres minuit Paris': (
      DateTime.utc(2026, 11, 15, 23).millisecondsSinceEpoch, '15112026'),
    'apres midi': (
      DateTime.utc(2026, 11, 15, 13, 50).millisecondsSinceEpoch, '15112026'),
    'matin UTC (veille aux Amériques, lendemain en Asie)': (
      DateTime.utc(2026, 11, 15, 3, 5).millisecondsSinceEpoch, '15112026'),
    // Nuit du passage à l'heure d'hiver en Europe (25/10/2026, 01:00 UTC).
    'changement d heure 00:30 UTC': (
      DateTime.utc(2026, 10, 25, 0, 30).millisecondsSinceEpoch, '24102026'),
    'changement d heure 01:30 UTC': (
      DateTime.utc(2026, 10, 25, 1, 30).millisecondsSinceEpoch, '25102026'),
    // Passage à l'heure d'été (29/03/2026, 01:00 UTC).
    'heure d ete 01:15 UTC': (
      DateTime.utc(2026, 3, 29, 1, 15).millisecondsSinceEpoch, '29032026'),
  };

  for (final e in cas.entries) {
    test('instant réel — ${e.key}', () {
      final (int ms, String dateStr) = e.value;
      final c = course(ms: ms, dateStr: dateStr);
      expect(c.heureDateTime.millisecondsSinceEpoch, ms,
          reason: 'l\'instant du départ est celui de la source, exactement');
      // ignore: avoid_print
      print('MES|${e.key}|local=${c.heureDateTime}'
          '|ancien calcul=${c.heureSurDateProgramme}'
          '|écart ancien (h)='
          '${c.heureDateTime.difference(c.heureSurDateProgramme).inHours}');
      // Échéance T−10 : exactement dix minutes avant le départ réel.
      final t10 = c.heureDateTime.subtract(const Duration(minutes: 10));
      expect(c.heureDateTime.difference(t10), const Duration(minutes: 10));
    });
  }

  test('NA-02 — le cas mesuré par la sonde S2 n\'a plus d\'écart', () {
    final int ms = DateTime.utc(2026, 11, 15, 23).millisecondsSinceEpoch;
    final c = course(ms: ms, dateStr: '15112026');
    final DateTime reel = DateTime.fromMillisecondsSinceEpoch(ms);
    expect(c.heureDateTime.difference(reel), Duration.zero);
    // L'ancien calcul reste disponible sous son vrai nom ; il diffère de
    // l'instant réel dès que le jour local n'est pas celui du programme.
    final bool jourDifferent = reel.day != 15;
    expect(c.heureSurDateProgramme == reel, !jourDifferent);
  });

  test('sérialisation : l\'instant survit au cache ; un JSON ancien se relit',
      () {
    final int ms = DateTime.utc(2026, 11, 15, 23).millisecondsSinceEpoch;
    final c = course(ms: ms, dateStr: '15112026');
    final relu = ZtCourse.fromJson(c.toJson());
    expect(relu.departEpochMs, ms);
    expect(relu.heureDateTime.millisecondsSinceEpoch, ms);
    expect(c.copyWith(nom: 'x').departEpochMs, ms);

    final ancien = Map<String, dynamic>.from(c.toJson())..remove('depart_ms');
    final reluAncien = ZtCourse.fromJson(ancien);
    expect(reluAncien.departEpochMs, isNull);
    expect(reluAncien.heureDateTime, reluAncien.heureSurDateProgramme,
        reason: 'repli : seule information disponible pour un cache ancien');
    expect(course(ms: null, dateStr: '15112026').toJson().containsKey('depart_ms'),
        isFalse, reason: 'la forme d\'un JSON historique est inchangée');
  });

  test('copyWith : un instant devenu contradictoire n\'est pas conservé', () {
    final int ms = DateTime.utc(2026, 11, 15, 13, 50).millisecondsSinceEpoch;
    final c = course(ms: ms, dateStr: '15112026');
    // Changer l'heure ou la date sans fournir d'instant : la copie suit son
    // heure déclarée, pas l'instant de la course d'origine.
    final decalee = c.copyWith(heure: '09:15', dateStr: '20112026');
    expect(decalee.departEpochMs, isNull);
    expect(decalee.heureDateTime, DateTime(2026, 11, 20, 9, 15));
    // Fournir l'instant : il fait foi.
    final int ms2 = DateTime.utc(2026, 11, 20, 8, 15).millisecondsSinceEpoch;
    expect(c.copyWith(heure: '09:15', departEpochMs: ms2).departEpochMs, ms2);
    // Ne rien changer à l'heure : l'instant est conservé.
    expect(c.copyWith(nom: 'x', heure: c.heure).departEpochMs, ms);
  });

  test('sentinelle conservée quand ni instant ni date ne sont connus', () {
    final c = course(ms: null, dateStr: '');
    expect(c.heureDateTime.year, 2000);
  });
}
