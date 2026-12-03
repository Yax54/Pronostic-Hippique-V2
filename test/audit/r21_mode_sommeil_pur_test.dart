// ══════════════════════════════════════════════════════════════════════════
// R21 §15 — Tests du module pur Mode Sommeil.
//
// Portée : logique de plage horaire UNIQUEMENT.
// Ne teste PAS : l'intégration dans la couche d'envoi (testée séparément),
// ni le comportement réel Android (impossible dans cet environnement).
// ══════════════════════════════════════════════════════════════════════════
import 'package:flutter_test/flutter_test.dart';
import 'package:pronostic_hippique/services/mode_sommeil.dart';

void main() {
  group('R21 §15 — décodage', () {
    test('valeur absente → inactive', () {
      final p = PlageSommeil.depuisJson(null);
      expect(p.actif, isFalse);
      expect(p.contient(DateTime(2026, 11, 30, 3)), isFalse);
    });

    test('JSON illisible → inactive (ne bloque rien)', () {
      expect(PlageSommeil.depuisJson('{pas du json').actif, isFalse);
      expect(PlageSommeil.depuisJson('[]').actif, isFalse);
      expect(PlageSommeil.depuisJson('"texte"').actif, isFalse);
    });

    test('fornat réel de l\'écran de réglages décodé exactement', () {
      const raw = '{"actif":true,"heureDebut":22,"minuteDebut":0,'
          '"heureFin":7,"minuteFin":0}';
      final p = PlageSommeil.depuisJson(raw);
      expect(p.actif, isTrue);
      expect(p.heureDebut, 22);
      expect(p.minuteDebut, 0);
      expect(p.heureFin, 7);
      expect(p.minuteFin, 0);
      expect(p.debutMin, 22 * 60);
      expect(p.finMin, 7 * 60);
      expect(p.traverseMinuit, isTrue);
    });

    test('aller-retour encode/décode stable', () {
      const p = PlageSommeil(
          actif: true,
          heureDebut: 23,
          minuteDebut: 30,
          heureFin: 6,
          minuteFin: 45);
      final q = PlageSommeil.depuisJson(p.encoder());
      expect(q.actif, p.actif);
      expect(q.heureDebut, p.heureDebut);
      expect(q.minuteDebut, p.minuteDebut);
      expect(q.heureFin, p.heureFin);
      expect(q.minuteFin, p.minuteFin);
      expect(q.encoder(), p.encoder());
    });

    test('champs partiels → valeurs par défaut de l\'écran', () {
      final p = PlageSommeil.depuisJson('{"actif":true}');
      expect(p.actif, isTrue);
      expect(p.heureDebut, 22);
      expect(p.minuteDebut, 0);
      expect(p.heureFin, 7);
      expect(p.minuteFin, 0);
    });
  });

  group('R21 §15 — plage traversant minuit (22:00 → 07:00)', () {
    const p = PlageSommeil(
        actif: true, heureDebut: 22, minuteDebut: 0, heureFin: 7, minuteFin: 0);

    test('début INCLUSIF : 22:00 est en sommeil', () {
      expect(p.contient(DateTime(2026, 11, 30, 22, 0)), isTrue);
    });

    test('fin EXCLUSIVE : 07:00 n\'est plus en sommeil', () {
      expect(p.contient(DateTime(2026, 11, 30, 7, 0)), isFalse);
    });

    test('cœur de nuit : 03:00 en sommeil', () {
      expect(p.contient(DateTime(2026, 11, 30, 3, 0)), isTrue);
    });

    test('23:59 en sommeil, 00:00 en sommeil', () {
      expect(p.contient(DateTime(2026, 11, 30, 23, 59)), isTrue);
      expect(p.contient(DateTime(2026, 11, 30, 0, 0)), isTrue);
    });

    test('journée : 12:00, 21:59, 06:59 corrects', () {
      expect(p.contient(DateTime(2026, 11, 30, 12, 0)), isFalse);
      expect(p.contient(DateTime(2026, 11, 30, 21, 59)), isFalse);
      expect(p.contient(DateTime(2026, 11, 30, 6, 59)), isTrue);
    });
  });

  group('R21 §15 — plage intra-journalière (01:00 → 05:00)', () {
    const p = PlageSommeil(
        actif: true, heureDebut: 1, minuteDebut: 0, heureFin: 5, minuteFin: 0);

    test('traverseMinuit = false', () => expect(p.traverseMinuit, isFalse));
    test('00:59 dehors / 01:00 dedans / 04:59 dedans / 05:00 dehors', () {
      expect(p.contient(DateTime(2026, 11, 30, 0, 59)), isFalse);
      expect(p.contient(DateTime(2026, 11, 30, 1, 0)), isTrue);
      expect(p.contient(DateTime(2026, 11, 30, 4, 59)), isTrue);
      expect(p.contient(DateTime(2026, 11, 30, 5, 0)), isFalse);
    });
  });

  group('R21 §15 — prochaine sortie de plage', () {
    test('inactive → null', () {
      expect(PlageSommeil.inactive.prochaineSortie(DateTime(2026, 11, 30, 3)),
          isNull);
    });

    test('hors plage → l\'instant lui-même (rien à attendre)', () {
      const p = PlageSommeil(
          actif: true,
          heureDebut: 22,
          minuteDebut: 0,
          heureFin: 7,
          minuteFin: 0);
      final t = DateTime(2026, 11, 30, 12, 0);
      expect(p.prochaineSortie(t), t);
    });

    test('traversant minuit, partie soir 23:00 → lendemain 07:00', () {
      const p = PlageSommeil(
          actif: true,
          heureDebut: 22,
          minuteDebut: 0,
          heureFin: 7,
          minuteFin: 0);
      final sortie = p.prochaineSortie(DateTime(2026, 11, 30, 23, 0));
      expect(sortie, DateTime(2026, 12, 1, 7, 0));
    });

    test('traversant minuit, partie matin 03:00 → même jour 07:00', () {
      const p = PlageSommeil(
          actif: true,
          heureDebut: 22,
          minuteDebut: 0,
          heureFin: 7,
          minuteFin: 0);
      final sortie = p.prochaineSortie(DateTime(2026, 11, 30, 3, 0));
      expect(sortie, DateTime(2026, 11, 30, 7, 0));
    });

    test('changement de mois : 31/10 23:00 → 01/11 07:00', () {
      const p = PlageSommeil(
          actif: true,
          heureDebut: 22,
          minuteDebut: 0,
          heureFin: 7,
          minuteFin: 0);
      expect(p.prochaineSortie(DateTime(2026, 10, 31, 23, 0)),
          DateTime(2026, 11, 1, 7, 0));
    });

    test('changement d\'année : 31/12 22:30 → 01/01 07:00', () {
      const p = PlageSommeil(
          actif: true,
          heureDebut: 22,
          minuteDebut: 0,
          heureFin: 7,
          minuteFin: 0);
      expect(p.prochaineSortie(DateTime(2026, 12, 31, 22, 30)),
          DateTime(2027, 1, 1, 7, 0));
    });

    test('année bissextile : 28/02/2028 23:00 → 29/02/2028 07:00', () {
      const p = PlageSommeil(
          actif: true,
          heureDebut: 22,
          minuteDebut: 0,
          heureFin: 7,
          minuteFin: 0);
      expect(p.prochaineSortie(DateTime(2028, 2, 28, 23, 0)),
          DateTime(2028, 2, 29, 7, 0));
    });

    test('intra-journalier 02:00 → 05:00 le même jour', () {
      const p = PlageSommeil(
          actif: true,
          heureDebut: 1,
          minuteDebut: 0,
          heureFin: 5,
          minuteFin: 0);
      expect(p.prochaineSortie(DateTime(2026, 11, 30, 2, 0)),
          DateTime(2026, 11, 30, 5, 0));
    });
  });

  group('R21 §15 — durées et cas limites', () {
    test('durée traversant minuit : 22:00→07:00 = 540 min', () {
      const p = PlageSommeil(
          actif: true,
          heureDebut: 22,
          minuteDebut: 0,
          heureFin: 7,
          minuteFin: 0);
      expect(p.dureeMin, 540);
    });

    test('durée intra-journalière : 01:00→05:00 = 240 min', () {
      const p = PlageSommeil(
          actif: true,
          heureDebut: 1,
          minuteDebut: 0,
          heureFin: 5,
          minuteFin: 0);
      expect(p.dureeMin, 240);
    });

    test(
        'plage nulle (07:00→07:00) : traverseMinuit = false, jamais en sommeil',
        () {
      const p = PlageSommeil(
          actif: true,
          heureDebut: 7,
          minuteDebut: 0,
          heureFin: 7,
          minuteFin: 0);
      expect(p.traverseMinuit, isFalse);
      expect(p.contient(DateTime(2026, 11, 30, 7, 0)), isFalse);
      expect(p.contient(DateTime(2026, 11, 30, 3, 0)), isFalse);
    });

    test('plage pleine journée (00:00→23:59)', () {
      const p = PlageSommeil(
          actif: true,
          heureDebut: 0,
          minuteDebut: 0,
          heureFin: 23,
          minuteFin: 59);
      expect(p.contient(DateTime(2026, 11, 30, 12, 0)), isTrue);
      expect(p.contient(DateTime(2026, 11, 30, 23, 59)), isFalse);
    });

    test('minutes non nulles respectées (22:30→06:15)', () {
      const p = PlageSommeil(
          actif: true,
          heureDebut: 22,
          minuteDebut: 30,
          heureFin: 6,
          minuteFin: 15);
      expect(p.contient(DateTime(2026, 11, 30, 22, 29)), isFalse);
      expect(p.contient(DateTime(2026, 11, 30, 22, 30)), isTrue);
      expect(p.contient(DateTime(2026, 11, 30, 6, 14)), isTrue);
      expect(p.contient(DateTime(2026, 11, 30, 6, 15)), isFalse);
    });
  });
}
