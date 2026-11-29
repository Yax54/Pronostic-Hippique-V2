// ═══════════════════════════════════════════════════════════════════════════
//  heureDateTime — MESURE NON TAUTOLOGIQUE DE L'INSTANT RESTITUÉ
//
//  OBJET : vérifier que `ZtCourse.heureDateTime` rend bien l'INSTANT ABSOLU
//          du départ à partir d'une paire (dateStr ddmmyyyy PARISIENNE,
//          heure PARISIENNE), sans réutiliser la fonction de conversion du
//          producteur (ce qui rendrait le test tautologique).
//
//  ⚠️ NON-TAUTOLOGIE ASSUMÉE : les attendus ci-dessous sont écrits en
//     HEURE UNIVERSALLE COORDONNÉE, à la main, sans appeler `fuseau_paris.dart`.
//     15:15 à Paris vaut 14:15 UTC en hiver et 13:15 UTC en été. Ces deux
//     égalités sont des FAITS de la règle européenne, pas un calcul délégué
//     au code testé.
//
//  POURQUOI C'EST IMPORTANT (conséquences mesurées, pas théoriques) :
//     `heureDateTime` alimente `estDansFenetre()` (cote_tracker_service.dart),
//     qui compare `depart.difference(DateTime.now()).inMinutes` et exige une
//     valeur dans [0, 30]. Un instant faux d'une ou deux heures neutralise le
//     critère R (mesuré : 50.0 au lieu de 75.0 dans b1_a22 avant correction).
// ═══════════════════════════════════════════════════════════════════════════
import 'package:flutter_test/flutter_test.dart';
import 'package:pronostic_hippique/models/zt_models.dart';

ZtCourse _course(String dateStr, String heure) => ZtCourse(
      numCourse: 5,
      anchor: 'R3C5',
      nom: 'PRIX DE MESURE',
      heure: heure,
      distance: '2700',
      prix: '55000',
      type: 'Attelé',
      piste: 'Cendrée',
      categorie: 'Groupe III',
      isQuinte: false,
      pronosticZt: const <int>[],
      partants: const <ZtPartant>[],
      dateStr: dateStr,
    );

void main() {
  group('H-1 — l\'instant restitué est l\'instant absolu du départ', () {
    test('hiver : 15:15 Paris = 14:15 UTC', () {
      final DateTime d = _course('05122026', '15:15').heureDateTime;
      expect(d.toUtc(), DateTime.utc(2026, 12, 5, 14, 15),
          reason: 'le 5 décembre, Paris est à UTC+1 : 15:15 locale = 14:15 UTC');
    });

    test('été : 15:15 Paris = 13:15 UTC', () {
      final DateTime d = _course('14072027', '15:15').heureDateTime;
      expect(d.toUtc(), DateTime.utc(2027, 7, 14, 13, 15),
          reason: 'le 14 juillet, Paris est à UTC+2 : 15:15 locale = 13:15 UTC. '
              'Un décalage constant de +1 h aurait donné 14:15 UTC.');
    });

    test('heure de nuit : 00:05 Paris le 14/07 = 22:05 UTC le 13/07', () {
      final DateTime d = _course('14072027', '00:05').heureDateTime;
      expect(d.toUtc(), DateTime.utc(2027, 7, 13, 22, 5),
          reason: 'la journée UTC est la VEILLE de la journée parisienne : '
              'c\'est précisément le cas où une reconstruction naïve en LOCAL '
              'déplace la course d\'un jour.');
    });

    test('les deux bascules 2026 sont respectées à la minute', () {
      // 29/03/2026 : à 01:00 UTC on passe à UTC+2. Une course à 03:00 Paris
      // est donc à 01:00 UTC ; une course à 02:30 Paris n'existe pas ce
      // jour-là (heure sautée), on ne la teste pas.
      final DateTime apresBascule =
          _course('29032026', '03:00').heureDateTime;
      expect(apresBascule.toUtc(), DateTime.utc(2026, 3, 29, 1, 0));

      // 25/10/2026 : à 01:00 UTC on repasse à UTC+1. Une course à 03:00 Paris
      // est donc à 02:00 UTC.
      final DateTime apresRetour = _course('25102026', '03:00').heureDateTime;
      expect(apresRetour.toUtc(), DateTime.utc(2026, 10, 25, 2, 0));
    });
  });

  group('H-2 — le repli reste un repli, il n\'invente pas une course', () {
    test('dateStr absent → passé lointain, jamais « aujourd\'hui »', () {
      final DateTime d = _course('', '15:15').heureDateTime;
      expect(d.year, 2000,
          reason: 'sans date, la course ne doit jamais être vue comme future');
    });

    test('dateStr malformé → repli, sans exception', () {
      final DateTime d = _course('abc', '15:15').heureDateTime;
      expect(d.year, 2000);
    });
  });
}
