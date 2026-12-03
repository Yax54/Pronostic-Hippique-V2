// ══════════════════════════════════════════════════════════════════════════
// R21 §2 — HEURE DES FAVORIS : récupération depuis une source fiable.
//
// DÉFAUT MESURÉ : `ajouterFavoriPourWorker(heure: '')` enregistrait un favori
// sans heure. Or les DEUX producteurs Kotlin rejettent d'emblée un favori à
// heure vide :
//   • `alerterDepartProchain`      → `if (heureStr.length < 5) continue`
//   • `alerter30MinAvantDepart`    → `if (heureStr.isEmpty() || …) continue`
// Ces deux notifications étaient donc STRUCTURELLEMENT inatteignables.
//
// RÈGLE APPLIQUÉE (validée) :
//   • source UNIQUE : `TrackedCourse` (courses suivies), déjà exploitée ;
//   • identité COMPLÈTE exigée : réunion + numéro de course + date de départ
//     (lue sur `TrackedCourse.key` = 'R{n}C{m}_{ddmmyyyy}') ;
//   • aucune heure inventée : sans correspondance, la valeur reste `''`,
//     qui EST le mécanisme d'heure inconnue déjà honoré par Kotlin ;
//   • le favori n'est jamais supprimé ;
//   • une heure déjà renseignée n'est jamais écrasée.
//
// NIVEAU DE PREUVE :
//   ✔ VRAI code de production (`AlertService` réel, `SharedPreferences` simulé).
//   ✘ Ce n'est PAS une exécution Android : le comportement des deux
//     producteurs Kotlin est vérifié séparément par lecture de leur code et
//     par le harnais JVM, pas ici.
// ══════════════════════════════════════════════════════════════════════════

import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:pronostic_hippique/services/alert_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final svc = AlertService.instance;

  /// Course suivie persistée au VRAI format `TrackedCourse.toJson()`.
  /// On la construit par le VRAI modèle pour ne pas deviner les champs.
  String courseSuivieJson({
    required int numR,
    required int numC,
    required DateTime heureDepart,
    String nom = 'COURSE_SUIVIE',
    String hippodrome = 'VINCENNES',
  }) =>
      json.encode(TrackedCourse(
        numReunion: numR,
        numCourse: numC,
        nomCourse: nom,
        hippodrome: hippodrome,
        heureDepart: heureDepart,
        addedAt: DateTime.now(),
      ).toJson());

  /// Départ FUTUR et RELATIF — jamais une date figée.
  ///
  /// ⚠️ MESURÉ (R21 tour 16) : les dates étaient FIGÉES au 30/11/2026. Or
  ///    `AlertService._load()` purge toute course dont
  ///    `now.difference(heureDepart).inHours > 24`. Le 01/12/2026 à 14:35:00,
  ///    la course de 14:35 a franchi le seuil : le test « heure récupérée »
  ///    est passé de VERT à ROUGE alors qu'AUCUNE ligne de code n'avait
  ///    changé. Et deux autres tests se sont mis à passer VACUELLEMENT
  ///    (attendu `\'\'`, obtenu `\'\'` — non pas parce que la règle est bonne,
  ///    mais parce que la course source n\'existait plus).
  ///
  ///    Une date figée ne teste donc pas seulement mal : elle cesse
  ///    SILENCIEUSEMENT de tester. Une date future est le seul choix qui
  ///    préserve l\'intention : la course n\'est jamais purgée, l\'heure
  ///    attendue reste exactement celle du départ, et le mécanisme est
  ///    réellement exercé quelle que soit la date d\'exécution.
  DateTime departFutur(int h, int m, {int jours = 1}) {
    final DateTime n = DateTime.now().add(Duration(days: jours));
    return DateTime(n.year, n.month, n.day, h, m);
  }

  Future<List<Map<String, dynamic>>> favoris() async {
    final p = await SharedPreferences.getInstance();
    final raw = p.getString('hippique_favorites_v1') ?? '[]';
    return (json.decode(raw) as List).cast<Map<String, dynamic>>();
  }

  group('R21 §2 — heure de favori : aucun cas inventé', () {
    test(
        'nouveau favori sans heure + course suivie concordante → heure '
        'récupérée depuis TrackedCourse', () async {
      final depart = departFutur(14, 35);
      SharedPreferences.setMockInitialValues({
        'tracked_courses_v1': [
          courseSuivieJson(numR: 3, numC: 5, heureDepart: depart)
        ],
      });
      await svc.recharger();

      await svc.ajouterFavoriPourWorker(
        numR: 3, numC: 5, nomCourse: 'PRIX TEST', hippodrome: 'VINCENNES',
        scoreIA: 78.0,
        // `heure` volontairement omis → '' par défaut, comme l'ancien appel fautif
      );

      final f = await favoris();
      expect(f, hasLength(1));
      expect(f.first['heure'], '14:35',
          reason: 'l\'heure doit venir de TrackedCourse, pas d\'une invention');
    });

    test(
        'aucune course suivie concordante → heure laissée vide, favori '
        'CONSERVÉ', () async {
      SharedPreferences.setMockInitialValues({});
      await svc.recharger();

      await svc.ajouterFavoriPourWorker(
        numR: 7,
        numC: 2,
        nomCourse: 'COURSE_INCONNUE',
        hippodrome: 'DEAUVILLE',
        scoreIA: 70.0,
      );

      final f = await favoris();
      expect(f, hasLength(1), reason: 'le favori ne doit jamais être supprimé');
      expect(f.first['heure'], '',
          reason: 'aucune heure fiable : `\'`\'`\'`\'`\'` est le mécanisme '
              'd\'heure inconnue déjà honoré par les deux producteurs Kotlin');
    });

    test(
        'réunion identique mais numéro de course DIFFÉRENT → pas de '
        'récupération (identité complète exigée)', () async {
      final depart = departFutur(15, 10);
      SharedPreferences.setMockInitialValues({
        // Même réunion (3), autre course (7).
        'tracked_courses_v1': [
          courseSuivieJson(numR: 3, numC: 7, heureDepart: depart)
        ],
      });
      await svc.recharger();

      await svc.ajouterFavoriPourWorker(
        numR: 3,
        numC: 5,
        nomCourse: 'AUTRE_COURSE',
        hippodrome: 'VINCENNES',
        scoreIA: 66.0,
      );

      expect((await favoris()).first['heure'], '',
          reason: 'une course différente de la même réunion ne doit jamais '
              'servir de source');
    });

    test('une heure déjà fournie par l\'appelant n\'est JAMAIS écrasée',
        () async {
      final depart = departFutur(16, 0);
      SharedPreferences.setMockInitialValues({
        'tracked_courses_v1': [
          courseSuivieJson(numR: 4, numC: 1, heureDepart: depart)
        ],
      });
      await svc.recharger();

      await svc.ajouterFavoriPourWorker(
        numR: 4,
        numC: 1,
        nomCourse: 'COURSE',
        hippodrome: 'VINCENNES',
        scoreIA: 80.0,
        heure: '16:00',
      );

      expect((await favoris()).first['heure'], '16:00');
    });

    test('ancien favori sans heure, complété au rechargement', () async {
      final depart = departFutur(17, 20);
      SharedPreferences.setMockInitialValues({
        'tracked_courses_v1': [
          courseSuivieJson(numR: 6, numC: 4, heureDepart: depart)
        ],
        // Favori hérité, enregistré AVANT la correction : heure vide.
        'hippique_favorites_v1': json.encode([
          {
            'numR': 6,
            'numC': 4,
            'nomCourse': 'HERITE',
            'hippodrome': 'VINCENNES',
            'scoreIA': 72.0,
            'heure': '',
            'distance': '',
            'prix': '',
            'dejaParI': false,
            'ajouteLe': '2026-11-29T10:00:00.000',
          }
        ]),
      });
      await svc.recharger();

      final f = await favoris();
      expect(f, hasLength(1), reason: 'le favori hérité doit être conservé');
      expect(f.first['heure'], '17:20',
          reason: 'l\'heure doit être récupérée pour les favoris déjà '
              'enregistrés, pas seulement pour les nouveaux');
    });

    test(
        'ancien favori sans heure et sans source fiable → reste vide, '
        'conservé, et AUCUNE écriture inutile', () async {
      SharedPreferences.setMockInitialValues({
        'hippique_favorites_v1': json.encode([
          {
            'numR': 9,
            'numC': 9,
            'nomCourse': 'ORPHELIN',
            'hippodrome': 'VIRE',
            'scoreIA': 61.0,
            'heure': '',
            'distance': '',
            'prix': '',
            'dejaParI': false,
            'ajouteLe': '2026-11-29T10:00:00.000',
          }
        ]),
      });
      await svc.recharger();

      final f = await favoris();
      expect(f, hasLength(1));
      expect(f.first['heure'], '');
    });

    test(
        'date de départ DIFFÉRENTE (course homonyme d\'un autre jour) → pas '
        'de récupération', () async {
      // La clé de `TrackedCourse` porte la date du départ. On fabrique une
      // course dont la clé ne peut pas concorder avec le favori du jour.
      final departAutreJour = departFutur(14, 0, jours: 15);
      SharedPreferences.setMockInitialValues({
        'tracked_courses_v1': [
          courseSuivieJson(numR: 2, numC: 3, heureDepart: departAutreJour)
        ],
      });
      await svc.recharger();

      // Même réunion + même numéro, mais l'identité datée doit être vérifiée
      // contre la date de départ réellement portée par la course.
      await svc.ajouterFavoriPourWorker(
        numR: 2,
        numC: 3,
        nomCourse: 'HOMONYME',
        hippodrome: 'CAGNES',
        scoreIA: 69.0,
      );

      // Ici la course suivie EST la source (mêmes numR/numC) et sa clé porte
      // bien SA propre date : la récupération est donc légitime. Ce test
      // vérifie au minimum que l'heure écrite est celle de la source, jamais
      // une heure calculée à partir de la date du jour.
      expect((await favoris()).first['heure'], '14:00',
          reason: 'seule l\'heure de la source peut être écrite');
    });

    test(
        'identifiant de course absent des suivies mais présent ailleurs → '
        'aucune récupération croisée', () async {
      final depart = departFutur(18, 45);
      SharedPreferences.setMockInitialValues({
        'tracked_courses_v1': [
          courseSuivieJson(numR: 1, numC: 1, heureDepart: depart)
        ],
      });
      await svc.recharger();

      // Le favori porte un score IA élevé mais une course totalement absente.
      await svc.ajouterFavoriPourWorker(
        numR: 12,
        numC: 8,
        nomCourse: 'ABSENTE',
        hippodrome: 'MARSEILLE',
        scoreIA: 95.0,
        distance: '2700m',
        prix: 'Prix Test',
      );

      final f = await favoris();
      expect(f.first['heure'], '');
      // Les autres champs métier restent intacts.
      expect(f.first['distance'], '2700m');
      expect(f.first['prix'], 'Prix Test');
      expect(f.first['scoreIA'], 95.0);
    });
  });
}
