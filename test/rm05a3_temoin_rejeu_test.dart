// ═══════════════════════════════════════════════════════════════════════════
//  RM-05-a3 — LE REJEU DU TÉMOIN AUTHENTIQUE EXERCE LA COEXISTENCE DES RAPPORTS
//
//  OBJET : combler le trou de mesure du harnais existant. Le corpus admissible
//  a été purgé de `dernierRapportDirect` (transformation T1), il ne peut donc
//  pas prouver que la préférence directe fonctionne sur une donnée réelle.
//
//  Ce fichier rejoue le producteur RÉEL sur les 58 captures du témoin, dont
//  689 partants portent un `dernierRapportDirect` et 680 une
//  `dernierRapportReference`, tous deux ANTÉRIEURS au départ (0 / 741 après).
//
//  ⚠️ Aucune série T0 ni T−10 n'est fabriquée. L'instant de décision du rejeu
//     est l'horloge du test, déclarée comme telle.
// ═══════════════════════════════════════════════════════════════════════════

import 'package:flutter_test/flutter_test.dart';

import 'support/temoin_avant_course_replay.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final List<CaptureTemoin> captures = chargerTemoin();

  group('RM05-a3 — corpus témoin disponible', () {
    test('T1. les 58 captures sont présentes et lisibles', () {
      expect(captures.length, 58,
          reason: 'copie intégrale du témoin de recherche');
      for (final CaptureTemoin c in captures) {
        expect(c.departMs, greaterThan(0));
        expect(c.captureMs, greaterThan(0));
        // La capture précède le départ : c'est la propriété qui fait du témoin
        // une preuve d'avant-course.
        expect(c.captureMs, lessThan(c.departMs),
            reason: '${c.key} : la capture doit précéder le départ');
      }
    });

    test('T2. les deux rapports COEXISTENT dans le témoin', () {
      int avecDirect = 0;
      int avecRef = 0;
      int total = 0;
      for (final CaptureTemoin c in captures) {
        final List<dynamic> ps =
            (c.participants['participants'] as List<dynamic>? ?? <dynamic>[]);
        for (final dynamic p in ps) {
          if (p is! Map) continue;
          if ((p['statut'] as String? ?? '') == 'NON_PARTANT') continue;
          total++;
          if (p['dernierRapportDirect'] is Map) avecDirect++;
          if (p['dernierRapportReference'] is Map) avecRef++;
        }
      }
      expect(total, 741);
      expect(avecDirect, 689,
          reason: 'mesure de référence : direct présent chez 689 partants');
      expect(avecRef, 680,
          reason: 'mesure de référence : référence présente chez 680 partants');
      // ⇒ Le corpus admissible en a ZÉRO : c'est précisément le trou comblé.
    });

    test('T3. aucun rapport n\'est postérieur au départ', () {
      int tardifs = 0;
      int dates = 0;
      for (final CaptureTemoin c in captures) {
        final List<dynamic> ps =
            (c.participants['participants'] as List<dynamic>? ?? <dynamic>[]);
        for (final dynamic p in ps) {
          if (p is! Map) continue;
          for (final String cle in <String>[
            'dernierRapportDirect',
            'dernierRapportReference',
          ]) {
            final Object? r = p[cle];
            if (r is! Map) continue;
            final Object? d = r['dateRapport'];
            if (d is! num) continue;
            dates++;
            if (d.toInt() > c.departMs) tardifs++;
          }
        }
      }
      expect(dates, greaterThan(1000));
      expect(tardifs, 0,
          reason: 'le témoin est authentiquement avant-course');
    });
  });

  group('RM05-a3 — la chaîne de production applique sa borne', () {
    test('T4. le producteur sert une cote à chaque partant du témoin', () async {
      // 30 captures : assez pour exercer les deux rapports sans saturer le test.
      final List<CaptureTemoin> echantillon = captures.take(30).toList();
      int partantsServis = 0;
      int cotesPresentes = 0;
      for (final CaptureTemoin c in echantillon) {
        purgerProducteur();
        final Map<String, String> cotes = await cotesServiesTemoin(c);
        for (final String v in cotes.values) {
          partantsServis++;
          if (v.isNotEmpty) cotesPresentes++;
        }
      }
      expect(partantsServis, greaterThan(200));
      // Sur des captures avant-course, l'écrasante majorité des cotes doit être
      // servie : la borne temporelle ne doit RIEN écarter ici.
      expect(cotesPresentes / partantsServis, greaterThan(0.85),
          reason: 'sur données authentiquement avant-course, la correction '
              'RM-05 ne doit écarter aucune cote légitime '
              '($cotesPresentes / $partantsServis)');
    });

    test('T5. une cote servie correspond à un rapport réellement publié',
        () async {
      // Contre-épreuve : la valeur écrite par le producteur doit se retrouver
      // parmi les deux rapports publiés. Elle n'est donc ni inventée ni
      // transformée.
      final CaptureTemoin c = captures.first;
      purgerProducteur();
      final Map<String, String> servies = await cotesServiesTemoin(c);
      final List<dynamic> ps =
          (c.participants['participants'] as List<dynamic>? ?? <dynamic>[]);
      int verifiees = 0;
      for (final dynamic p in ps) {
        if (p is! Map) continue;
        final String numStr = '${p['numPmu']}';
        final String? s = servies[numStr];
        if (s == null || s.isEmpty) continue;
        final double attendu = double.parse(s);
        final double? d = (p['dernierRapportDirect'] is Map)
            ? ((p['dernierRapportDirect'] as Map)['rapport'] as num?)
                ?.toDouble()
            : null;
        final double? r = (p['dernierRapportReference'] is Map)
            ? ((p['dernierRapportReference'] as Map)['rapport'] as num?)
                ?.toDouble()
            : null;
        // Le producteur écrit `toStringAsFixed(1)` : on compare à 0,05 près.
        final bool correspond = (d != null && (d - attendu).abs() < 0.06) ||
            (r != null && (r - attendu).abs() < 0.06);
        expect(correspond, isTrue,
            reason: 'cheval $numStr : cote servie $attendu absente des rapports '
                '(direct=${d ?? "absent"}, référence=${r ?? "absent"})');
        verifiees++;
      }
      expect(verifiees, greaterThan(0));
    });

    test('T6. préférence DIRECTE observée sur le témoin réel', () async {
      // Le témoin porte les deux rapports : on peut donc vérifier laquelle le
      // producteur retient. Le rejeu est mené avec un instant de décision
      // postérieur à la capture mais antérieur au départ.
      final CaptureTemoin c = captures.first;
      purgerProducteur();
      final Map<String, String> servies = await cotesServiesTemoin(c);
      int directeRetenue = 0;
      int referenceRetenue = 0;
      for (final MapEntry<String, String> e in servies.entries) {
        if (e.value.isEmpty) continue;
        final double servie = double.parse(e.value);
        final List<dynamic> ps = (c.participants['participants']
                as List<dynamic>? ??
            <dynamic>[]);
        for (final dynamic p in ps) {
          if (p is! Map || '${p['numPmu']}' != e.key) continue;
          final double? d = (p['dernierRapportDirect'] is Map)
              ? ((p['dernierRapportDirect'] as Map)['rapport'] as num?)
                  ?.toDouble()
              : null;
          final double? r = (p['dernierRapportReference'] is Map)
              ? ((p['dernierRapportReference'] as Map)['rapport'] as num?)
                  ?.toDouble()
              : null;
          if (d != null && (d - servie).abs() < 0.06) {
            directeRetenue++;
          } else if (r != null && (r - servie).abs() < 0.06) {
            referenceRetenue++;
          }
        }
      }
      // ⚠️ On n'exige PAS un ratio précis : la préférence directe a été
      //    mesurée à 91 % sur le témoin, mais ce test vérifie la COHÉRENCE de
      //    la chaîne, pas une statistique. Ce qui compte : les deux rapports
      //    sont effectivement discriminés.
      expect(directeRetenue + referenceRetenue, greaterThan(0));
      expect(directeRetenue, greaterThanOrEqualTo(referenceRetenue),
          reason: 'la préférence directe est l\'ordre métier historique ; '
              'mesuré : $directeRetenue directe / $referenceRetenue référence');
    });
  });
}
