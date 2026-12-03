// ══════════════════════════════════════════════════════════════════════════
// R21 §15 — décision report / abandon sous Mode Sommeil.
//
// Ces tests vérifient que la décision découle UNIQUEMENT de la définition
// documentée des types d'alerte et de l'heure de départ, sans seuil inventé.
// ══════════════════════════════════════════════════════════════════════════
import 'package:flutter_test/flutter_test.dart';
import 'package:pronostic_hippique/services/mode_sommeil.dart';

const _plageNuit = PlageSommeil(
    actif: true, heureDebut: 22, minuteDebut: 0, heureFin: 7, minuteFin: 0);

void main() {
  group('R21 §15 — hors plage : émission immédiate', () {
    test('alerte de départ à 12:00 → émettre', () {
      expect(
        deciderSousSommeil(
          type: 'rappelMise',
          heureDepart: DateTime(2026, 11, 30, 15, 0),
          instant: DateTime(2026, 11, 30, 12, 0),
          plage: _plageNuit,
        ),
        IssueSommeil.emettreMaintenant,
      );
    });

    test('plage inactive → émettre même à 03:00', () {
      expect(
        deciderSousSommeil(
          type: 'rappelMise',
          heureDepart: DateTime(2026, 11, 30, 15, 0),
          instant: DateTime(2026, 11, 30, 3, 0),
          plage: PlageSommeil.inactive,
        ),
        IssueSommeil.emettreMaintenant,
      );
    });
  });

  group('R21 §15 — dans la plage : types non liés au départ conservés', () {
    for (final t in [
      'resultatsGagnant',
      'resultatsPerdant',
      'gainTardif',
      'conseilIA',
    ]) {
      test('$t à 03:00 → conservé pour la sortie', () {
        expect(
          deciderSousSommeil(
            type: t,
            heureDepart: DateTime(2026, 11, 29, 15, 0), // déjà passée
            instant: DateTime(2026, 11, 30, 3, 0),
            plage: _plageNuit,
          ),
          IssueSommeil.conserverPourLaSortie,
        );
      });
    }

    test('une alerte SANS heureDepart est conservée (jamais détruite)', () {
      expect(
        deciderSousSommeil(
          type: 'gainTardif',
          heureDepart: null,
          instant: DateTime(2026, 11, 30, 2, 0),
          plage: _plageNuit,
        ),
        IssueSommeil.conserverPourLaSortie,
      );
    });
  });

  group('R21 §15 — dans la plage : rappels liés au départ', () {
    test('22:30, départ demain 14:00 → conservé (utile à 07:00)', () {
      expect(
        deciderSousSommeil(
          type: 'rappelMise',
          heureDepart: DateTime(2026, 12, 1, 14, 0),
          instant: DateTime(2026, 11, 30, 22, 30),
          plage: _plageNuit,
        ),
        IssueSommeil.conserverPourLaSortie,
      );
    });

    test('23:00, départ aujourd\'hui 23:30 → ABANDONNÉ (départ avant 07:00)',
        () {
      expect(
        deciderSousSommeil(
          type: 'rappelMise',
          heureDepart: DateTime(2026, 11, 30, 23, 30),
          instant: DateTime(2026, 11, 30, 23, 0),
          plage: _plageNuit,
        ),
        IssueSommeil.abandonnerObsolete,
      );
    });

    test('03:00, départ aujourd\'hui 06:00 → ABANDONNÉ (06:00 < 07:00)', () {
      expect(
        deciderSousSommeil(
          type: 'courseImminente',
          heureDepart: DateTime(2026, 11, 30, 6, 0),
          instant: DateTime(2026, 11, 30, 3, 0),
          plage: _plageNuit,
        ),
        IssueSommeil.abandonnerObsolete,
      );
    });

    test('03:00, départ aujourd\'hui 09:00 → conservé (09:00 > 07:00)', () {
      expect(
        deciderSousSommeil(
          type: 'courseImminente',
          heureDepart: DateTime(2026, 11, 30, 9, 0),
          instant: DateTime(2026, 11, 30, 3, 0),
          plage: _plageNuit,
        ),
        IssueSommeil.conserverPourLaSortie,
      );
    });

    test('heure de départ inconnue → conservé, jamais détruit', () {
      expect(
        deciderSousSommeil(
          type: 'rappelMise',
          heureDepart: null,
          instant: DateTime(2026, 11, 30, 3, 0),
          plage: _plageNuit,
        ),
        IssueSommeil.conserverPourLaSortie,
      );
    });

    test('les 5 types liés au départ sont tous traités', () {
      for (final t in typesLiesAuDepart) {
        final issue = deciderSousSommeil(
          type: t,
          heureDepart: DateTime(2026, 11, 30, 5, 0), // avant la sortie
          instant: DateTime(2026, 11, 30, 3, 0),
          plage: _plageNuit,
        );
        expect(issue, IssueSommeil.abandonnerObsolete, reason: 'type=$t');
      }
    });

    test('un type non listé n\'est jamais abandonné', () {
      expect(
        deciderSousSommeil(
          type: 'typeInconnu',
          heureDepart: DateTime(2026, 11, 30, 5, 0),
          instant: DateTime(2026, 11, 30, 3, 0),
          plage: _plageNuit,
        ),
        IssueSommeil.conserverPourLaSortie,
      );
    });
  });

  group('R21 §15 — plage intra-journalière 01:00→05:00', () {
    const plage = PlageSommeil(
        actif: true, heureDebut: 1, minuteDebut: 0, heureFin: 5, minuteFin: 0);

    test('02:00, départ 04:30 → ABANDONNÉ (04:30 < 05:00)', () {
      expect(
        deciderSousSommeil(
          type: 'derniereChance',
          heureDepart: DateTime(2026, 11, 30, 4, 30),
          instant: DateTime(2026, 11, 30, 2, 0),
          plage: plage,
        ),
        IssueSommeil.abandonnerObsolete,
      );
    });

    test('02:00, départ 06:00 → conservé', () {
      expect(
        deciderSousSommeil(
          type: 'derniereChance',
          heureDepart: DateTime(2026, 11, 30, 6, 0),
          instant: DateTime(2026, 11, 30, 2, 0),
          plage: plage,
        ),
        IssueSommeil.conserverPourLaSortie,
      );
    });

    test('06:00 (hors plage) → émettre', () {
      expect(
        deciderSousSommeil(
          type: 'derniereChance',
          heureDepart: DateTime(2026, 11, 30, 6, 30),
          instant: DateTime(2026, 11, 30, 6, 0),
          plage: plage,
        ),
        IssueSommeil.emettreMaintenant,
      );
    });
  });
}
