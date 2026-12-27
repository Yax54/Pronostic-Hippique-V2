// ═══════════════════════════════════════════════════════════════════════════
//  BLOC 3 / LOT 2 — §4 A47 : CONTRE-ÉPREUVE « chargerPartantsCourse »
//
//  QUESTION POSÉE PAR LA CONSIGNE : « `chargerPartantsCourse` : intervenir
//  uniquement si une contre-épreuve démontre une attribution à la mauvaise
//  journée. »
//
//  MÉCANISME OBSERVÉ (zone_turf_service.dart:2839) :
//      final dateStr = course.dateStr.isNotEmpty ? course.dateStr : _todayStr();
//  Autrement dit : quand la course ne porte pas son jour, l'acquisition est
//  attribuée au JOUR COURANT (`_todayStr()`), même si la course appartient
//  à une autre journée (le jour est alors établi par sa réunion ou par son
//  instant de départ publié `departEpochMs`).
//
//  CE FICHIER MESURE, URL À L'APPUI, LE JOUR RÉELLEMENT DEMANDÉ AU PMU.
//  ⚠️ Aucune formule, aucun seuil, aucun poids n'est touché.
// ═══════════════════════════════════════════════════════════════════════════

import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:pronostic_hippique/models/zt_models.dart';
import 'package:pronostic_hippique/services/zone_turf_service.dart';

String _ddmmyyyy(DateTime d) =>
    '${d.day.toString().padLeft(2, '0')}'
    '${d.month.toString().padLeft(2, '0')}'
    '${d.year}';

const String _participants = '{"participants": ['
    '{"numPmu": 1, "nom": "CHEVAL_A47", "statut": "PARTANT", "age": 6,'
    ' "sexe": "H"}'
    ']}';

/// Exécute [action] avec un réseau PMU simulé et retourne les URL demandées.
Future<List<Uri>> _avecJournal(Future<void> Function() action) async {
  final List<Uri> urls = <Uri>[];
  final client = MockClient((request) async {
    urls.add(request.url);
    if (request.url.path.contains('performances-detaillees')) {
      return http.Response('{"coursesCourues": []}', 200,
          headers: {'content-type': 'application/json'});
    }
    if (request.url.path.contains('participants')) {
      return http.Response(_participants, 200,
          headers: {'content-type': 'application/json'});
    }
    return http.Response(jsonEncode({'programme': {'reunions': []}}), 200,
        headers: {'content-type': 'application/json'});
  });
  await http.runWithClient(action, () => client);
  return urls;
}

ZtCourse _course({
  required String dateStr,
  int? departEpochMs,
  String heure = '13:45',
}) =>
    ZtCourse(
      numCourse: 1,
      anchor: 'R1C1',
      nom: 'PRIX A47 PARTANTS',
      heure: heure,
      distance: '2100m',
      prix: '30 000',
      type: 'Attelé',
      piste: 'Cendrée',
      categorie: '',
      isQuinte: false,
      pronosticZt: const <int>[],
      partants: const <ZtPartant>[],
      dateStr: dateStr,
      departEpochMs: departEpochMs,
    );

ZtReunion _reunion(String dateStr) => ZtReunion(
      code: 'R1',
      lieu: 'VINCENNES',
      discipline: 'Attelé',
      dateStr: dateStr,
      courses: const <ZtCourse>[],
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final DateTime aujourdhui = DateTime.now();
  final DateTime autreJour = aujourdhui.subtract(const Duration(days: 3));
  final String aujourdhuiStr = _ddmmyyyy(aujourdhui);
  final String autreJourStr = _ddmmyyyy(autreJour);

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    SharedPreferences.resetStatic();
    ZoneTurfService.viderCachePourResetComplet();
  });

  // ── 1 ────────────────────────────────────────────────────────────────────
  test('A47-P1 TÉMOIN — la course porte son jour ⇒ ce jour est demandé',
      () async {
    final List<Uri> urls = await _avecJournal(() async {
      await ZoneTurfService.chargerPartantsCourse(
        _course(dateStr: autreJourStr),
        _reunion(autreJourStr),
      );
    });

    // ignore: avoid_print
    print('[MESURE A47-P1] urls=${urls.map((u) => u.path).toList()}');

    expect(urls, isNotEmpty);
    expect(urls.any((u) => u.path.contains('/$autreJourStr/')), isTrue,
        reason: '★ le jour PORTÉ par la course est celui demandé');
    expect(urls.any((u) => u.path.contains('/$aujourdhuiStr/')), isFalse,
        reason: '★ et jamais celui du jour courant');
  });

  // ── 2 ────────────────────────────────────────────────────────────────────
  //  LE POINT DISCRIMINANT : la course ne porte pas son jour (`dateStr` vide)
  //  mais sa RÉUNION le porte (`reunion.dateStr`) — cas d'un objet construit
  //  sans propagation de la date (cf. `ZtReunion.fromJson`, qui propage, et
  //  les constructions directes, qui ne le font pas).
  test('A47-P2 CONTRE-ÉPREUVE — `dateStr` vide, jour établi par la réunion '
      '⇒ quel jour est réellement demandé ?', () async {
    final List<Uri> urls = await _avecJournal(() async {
      await ZoneTurfService.chargerPartantsCourse(
        _course(dateStr: ''),
        _reunion(autreJourStr),
      );
    });

    // ignore: avoid_print
    print('[MESURE A47-P2] urls=${urls.map((u) => u.path).toList()} '
        'attendu=$autreJourStr jourCourant=$aujourdhuiStr');

    final bool demandeLeBonJour =
        urls.any((u) => u.path.contains('/$autreJourStr/'));
    final bool demandeAujourdhui =
        urls.any((u) => u.path.contains('/$aujourdhuiStr/'));

    // ignore: avoid_print
    print('[MESURE A47-P2] bonJour=$demandeLeBonJour '
        'jourCourant=$demandeAujourdhui');

    expect(demandeLeBonJour, isTrue,
        reason: '★ le jour ÉTABLI par la réunion doit être celui demandé — '
            'le jour courant ne doit pas être substitué');
    expect(demandeAujourdhui, isFalse,
        reason: '★ aucune attribution au jour courant quand le jour est connu');
  });

  // ── 3 ────────────────────────────────────────────────────────────────────
  //  FRONTIÈRE N° 1 (consigne de reprise) : LE JOUR CIVIL D'UN DÉPART N'EST
  //  PAS LE JOUR DU PROGRAMME. Une course du programme du 24/12 peut partir le
  //  25/12 à 00:15. Utiliser le jour civil de `departEpochMs` comme identité
  //  de PROGRAMME serait donc faux d'un jour dans ce cas — et, en l'absence de
  //  toute autre source, ce serait une date SUPPOSÉE.
  //
  //  MESURE : `dateStr` vide, `reunion.dateStr` vide, seul `departEpochMs`
  //  présent ⇒ l'ancien code demandait le jour du départ (ou le jour courant
  //  avant la 3ᵉ passe). Aucune identité de programme n'est démontrée.
  test('A47-P3 TÉMOIN — `dateStr` ET `reunion.dateStr` vides, seul '
      '`departEpochMs` présent ⇒ aucune acquisition (aucune date supposée)',
      () async {
    // Instant de départ publié : 3 jours plus tôt, milieu de journée UTC.
    final int departMs =
        DateTime.utc(autreJour.year, autreJour.month, autreJour.day, 12)
            .millisecondsSinceEpoch;

    final List<Uri> urls = await _avecJournal(() async {
      await ZoneTurfService.chargerPartantsCourse(
        _course(dateStr: '', departEpochMs: departMs),
        _reunion(''),
      );
    });

    // ignore: avoid_print
    print('[MESURE A47-P3] urls=${urls.map((u) => u.path).toList()} '
        'depart=$autreJourStr jourCourant=$aujourdhuiStr');

    expect(urls, isEmpty,
        reason: '★ le jour civil du DÉPART ne démontre pas le jour du '
            'PROGRAMME : aucune requête ne doit partir');
    expect(urls.any((u) => u.path.contains('/$autreJourStr/')), isFalse,
        reason: '★ le jour du départ n\'est pas une identité de programme');
    expect(urls.any((u) => u.path.contains('/$aujourdhuiStr/')), isFalse,
        reason: '★ et le jour courant n\'est pas une identité démontrée');
  });

  // ── 4 ────────────────────────────────────────────────────────────────────
  //  FRONTIÈRE N° 2 (consigne de reprise) : « lorsque toute date est inconnue,
  //  vérifier que le repli `_todayStr()` ne peut pas attribuer les participants
  //  d'une autre course à une course historique non identifiée. Une date
  //  supposée ne constitue pas une identité démontrée. »
  //
  //  MESURE : quand AUCUNE source ne porte de jour, l'acquisition était
  //  attribuée au jour COURANT. Pour une course historique dont la date a été
  //  perdue (cache antérieur, objet construit sans date), les partants
  //  d'AUJOURD'HUI étaient donc rattachés à cette course d'un AUTRE jour.
  test('A47-P4 CONTRE-ÉPREUVE — toutes dates INCONNUES ⇒ aucune acquisition '
      'ne peut être attribuée à un jour SUPPOSÉ', () async {
    final List<Uri> urls = await _avecJournal(() async {
      await ZoneTurfService.chargerPartantsCourse(
        _course(dateStr: ''),
        _reunion(''),
      );
    });

    // ignore: avoid_print
    print('[MESURE A47-P4] urls=${urls.map((u) => u.path).toList()} '
        'jourCourant=$aujourdhuiStr');

    expect(urls.any((u) => u.path.contains('/$aujourdhuiStr/')), isFalse,
        reason: '★ le jour courant est une date SUPPOSÉE : il n\'identifie pas '
            'une course historique non datée — aucune requête ne doit partir');
    expect(urls, isEmpty,
        reason: '★ « ne rien acquérir plutôt que d\'inventer une identité »');
  });

  // ── 5 ────────────────────────────────────────────────────────────────────
  //  FRONTIÈRE N° 1 (consigne de reprise) : « programme du jour J avec départ
  //  réel à J+1 après minuit : conserver la bonne identité de programme pour
  //  les acquisitions PMU. »
  //
  //  L'instant publié tombe le LENDEMAIN (J+1 à 00:15) mais la course
  //  appartient au PROGRAMME de J. L'identité de programme doit primer :
  //  c'est `dateStr` de la course, pas le jour civil du départ.
  test('A47-P5 TÉMOIN — programme du 24/12 partant le 25/12 à 00:15 ⇒ '
      'l\'acquisition reste celle du PROGRAMME (24/12)', () async {
    final DateTime jourProgramme = autreJour;
    final String jourProgrammeStr = _ddmmyyyy(jourProgramme);
    final DateTime lendemain = jourProgramme.add(const Duration(days: 1));
    final String lendemainStr = _ddmmyyyy(lendemain);

    // Départ publié : J+1 à 00:15 (heure locale).
    final int departMs =
        DateTime(lendemain.year, lendemain.month, lendemain.day, 0, 15)
            .millisecondsSinceEpoch;

    final List<Uri> urls = await _avecJournal(() async {
      await ZoneTurfService.chargerPartantsCourse(
        _course(dateStr: jourProgrammeStr, departEpochMs: departMs, heure: '00:15'),
        _reunion(jourProgrammeStr),
      );
    });

    // ignore: avoid_print
    print('[MESURE A47-P5] urls=${urls.map((u) => u.path).toList()} '
        'programme=$jourProgrammeStr lendemain=$lendemainStr');

    expect(urls.any((u) => u.path.contains('/$jourProgrammeStr/')), isTrue,
        reason: '★ l\'identité de PROGRAMME (24/12) est celle de l\'acquisition');
    expect(urls.any((u) => u.path.contains('/$lendemainStr/')), isFalse,
        reason: '★ le jour civil du DÉPART (25/12) n\'est pas le jour du '
            'programme — il ne doit pas piloter l\'acquisition');
  });
}
