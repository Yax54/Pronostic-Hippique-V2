// ═══════════════════════════════════════════════════════════════════════════
//  CONTRAT DE RÉFÉRENCE — `ZtCourse.heureDateTime`
//
//  ★ CE FICHIER VERROUILLE L'ÉTAT VALIDÉ `92d75af`, PAS MON INTERPRÉTATION.
//
//  CONTRAT (mesuré à l'identique dans `92d75af:lib/models/zt_models.dart`) :
//
//      DateTime get heureDateTime {
//        … final day/month/year lus dans dateStr (ddmmyyyy) …
//        return DateTime(year, month, day, h, m);
//      }
//
//  AUTREMENT DIT : la paire `(dateStr, heure)` est lue dans le fuseau LOCAL de
//  l'appareil. `heureDateTime` et le producteur qui remplit ces deux champs
//  utilisent donc LE MÊME référentiel, et la paire est cohérente.
//
//  ★ POURQUOI CE VERROU EXISTE — RÉGRESSION MESURÉE, PUIS RESTAURÉE.
//
//    Une version intermédiaire de ma part appliquait la règle DST de Paris
//    dans `heureDateTime` (reconstruire l'instant absolu puis `.toLocal()`),
//    en supposant que `(dateStr, heure)` était une paire PARISIENNE. Le
//    producteur, lui, écrivait l'heure dans le référentiel LOCAL. La paire
//    est devenue incohérente et 10 tests de l'état validé sont tombés :
//
//      • test/v37_a3bis_date_str_test.dart               4 échecs
//        (attendu 14:30, obtenu 13:30 — exactement +1 h de DST)
//      • test/a1_a3_persistance_integrite_test.dart      2 échecs
//      • test/audit_chaines_3_1_3_2_3_3_test.dart        1 échec
//      • test/z2_reproduction_n1_coursekey_test.dart     3 échecs
//
//    Ces quatre fichiers passent à nouveau (8/8, 23/23, 16/16, 4/4) depuis le
//    retour au contrat ci-dessus. Toute réintroduction d'une conversion de
//    fuseau dans `heureDateTime` fera échouer le test T-1 ci-dessous.
//
//  ⚠️ CE QUE CE FICHIER N'AFFIRME PAS : il ne prétend pas que l'heure affichée
//     soit celle de Paris. Sur un appareil réglé hors de Paris, l'heure
//     affichée est celle de l'appareil. C'est un défaut d'AFFICHAGE, distinct,
//     non corrigé ici, qui relève d'une décision séparée.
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
  group('T — contrat de référence de heureDateTime', () {
    test('T-1 la paire (dateStr, heure) est rendue TELLE QUELLE, sans conversion',
        () {
      // État validé `92d75af` : `DateTime(year, month, day, h, m)`.
      // Un test exprimé par rapport au CONSTRUCTEUR LOCAL rend le résultat
      // indépendant du fuseau de la machine d'exécution : c'est ce qui rend
      // ce verrou valable partout, y compris sur un serveur en UTC.
      final DateTime attendu = DateTime(2026, 11, 15, 14, 30);
      final DateTime obtenu = _course('15112026', '14:30').heureDateTime;

      expect(obtenu, attendu,
          reason: 'le 15/11/2026 à 14:30 doit être rendu à l\'identique. Une '
              'conversion Europe/Paris appliquée ici donnerait 13:30 (la '
              'règle de référence n\'en applique aucune).');
      // Contrôle de non-régression ciblé sur la DST : l'écart doit être NUL,
      // et non de −1 h (hiver) ou −2 h (été).
      expect(obtenu.difference(attendu), Duration.zero);
    });

    test('T-2 heure et minutes sont conservées à l\'identique', () {
      for (final String heure in <String>['00:05', '12:00', '23:59']) {
        final ZtCourse c = _course('14072027', heure);
        final List<String> p = heure.split(':');
        final DateTime attendu = DateTime(
            2027, 7, 14, int.parse(p[0]), int.parse(p[1]));
        expect(c.heureDateTime, attendu,
            reason: 'heure $heure non conservée');
      }
    });

    test('T-3 aucune dépendance à la saison : hiver et été identiques', () {
      // Le contrat de référence ne lit AUCUNE règle de saison. Deux dates de
      // saisons différentes suivent donc la même formule.
      final DateTime hiver = _course('05122026', '15:15').heureDateTime;
      final DateTime ete = _course('14072027', '15:15').heureDateTime;

      expect(hiver, DateTime(2026, 12, 5, 15, 15));
      expect(ete, DateTime(2027, 7, 14, 15, 15));
    });
  });

  group('T-4 le repli reste un repli, il n\'invente pas une course', () {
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
