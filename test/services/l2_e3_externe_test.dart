// ═══════════════════════════════════════════════════════════════════════════
//  LOT 2 / É3 — LECTURE EXTERNE ÉTENDUE : T−10 ET PARTIELS
//  PREUVES T1 → T6 + CONTRE-ÉPREUVES (L2-3.1 → L2-3.9)
//
//  ── CE QUE CE FICHIER DOIT DÉMONTRER ────────────────────────────────────
//
//    T1  L2-3.4  les QUATRE cas du plan : 14h45 éligible, 14h50 éligible
//                (ÉGALITÉ T−10), 14h55 non, après départ non — et le test
//                ÉCHOUERAIT avec la formule inversée de la v1.
//    T2  L2-3.5  heure de départ inconnue ⇒ NULL, JAMAIS true.
//    T3  L2-3.6  classement 8/16 ⇒ partiel ; les 8 absents ne reçoivent
//                AUCUNE valeur (ni favorable, ni défavorable).
//    T4  L2-3.7  ZÉRO requête réseau : compteur de transports sollicités.
//    T5  L2-3.8  report de course ⇒ éligibilité RECALCULÉE, aucun true figé.
//    T6  L2-3.9  fuseau : départ d'hiver (+1) et départ d'été (+2).
//
//    P   L2-3.3  persistance c56_reference_externe / ARB-17 :
//                acquisitions distinctes, doublons techniques,
//                avant/après T−10, changement d'heure de départ,
//                aucun écrasement de `acquis_le`.
//    N   L2-3.1  aucune altération de T₀, aucune contamination.
//
//  ── PRINCIPE DE MESURE ─────────────────────────────────────────────────
//
//  Les attendus sont ÉCRITS EN CLAIR dans les tests (14h45, 14h50, …), et non
//  recalculés par la fonction testée : un test qui réutiliserait la formule
//  pour vérifier la formule serait tautologique.
//
//  ⚠️ AUCUNE règle temporelle historique n'est modifiée pour faciliter un
//     test. `kTolerancePublication = 2 min` n'est ni lu ni touché ici.
// ═══════════════════════════════════════════════════════════════════════════

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:pronostic_hippique/data/connaissances/_adapters/depot_sqlite.dart';
import 'package:pronostic_hippique/services/lecture_externe_t0.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

/// Instant de départ de référence : 14 h 00 UTC (même valeur absolue partout).
final DateTime depart = DateTime.utc(2026, 6, 14, 14, 0, 0);

void main() {
  // ═══════════════════════════════════════════════════════════════════════
  group('T1 — L2-3.4 : les quatre cas du plan, signe de la condition', () {
    test('T1.a — 14h45 pour un départ à 14h00 : ÉLIGIBLE (15 min de marge)',
        () {
      final v = calculerDisponibiliteT10(
        acquisLe: DateTime.utc(2026, 6, 14, 13, 45),
        heureDepart: depart,
      );
      expect(v.disponibilite, DisponibiliteT10.disponible);
      expect(v.estDisponible, isTrue);
      expect(v.margeMinutes, 15);
      // Valeur destinée à la colonne : 1.
      expect(v.valeurColonne, 1);
    });

    test(
        'T1.b — 14h50 pour un départ à 14h00 : ÉLIGIBLE '
        '(ÉGALITÉ EXACTE de 10 min ADMISE)', () {
      final v = calculerDisponibiliteT10(
        acquisLe: DateTime.utc(2026, 6, 14, 13, 50),
        heureDepart: depart,
      );
      // ★ C'est L'assertion qui distingue `>=` de `>`. Avec `>`, elle serait
      //   rouge : l'égalité stricte à T−10 doit être admissible.
      expect(v.disponibilite, DisponibiliteT10.disponible);
      expect(v.margeMinutes, 10);
      expect(v.valeurColonne, 1);
    });

    test('T1.c — 14h55 pour un départ à 14h00 : NON éligible (5 min)', () {
      final v = calculerDisponibiliteT10(
        acquisLe: DateTime.utc(2026, 6, 14, 13, 55),
        heureDepart: depart,
      );
      expect(v.disponibilite, DisponibiliteT10.indisponible);
      expect(v.estDisponible, isFalse);
      expect(v.margeMinutes, 5);
      expect(v.valeurColonne, 0);
    });

    test('T1.d — acquisition APRÈS le départ : NON éligible (fuite)', () {
      final v = calculerDisponibiliteT10(
        acquisLe: DateTime.utc(2026, 6, 14, 14, 30),
        heureDepart: depart,
      );
      expect(v.disponibilite, DisponibiliteT10.indisponible);
      expect(v.margeMinutes, -30);
      expect(v.valeurColonne, 0);
    });

    test(
        'T1.e — ★ CONTRE-ÉPREUVE : la formule INVERSEE de la v1 aurait '
        'annoncé ÉLIGIBLE une acquisition postérieure au départ', () {
      // La v1 écrivait : `acquisLe.difference(heureDepart) >= 10 min` — soit
      // « acquis au moins 10 min APRÈS le départ », l'inverse exact.
      final DateTime acquisApres = DateTime.utc(2026, 6, 14, 14, 30);
      final bool formuleInversee =
          acquisApres.difference(depart) >= kFenetreVerrouillageT10;
      expect(formuleInversee, isTrue,
          reason: 'La formule v1 est bien satisfaite ici — c\'est le défaut.');

      final VerdictT10 v = calculerDisponibiliteT10(
        acquisLe: acquisApres,
        heureDepart: depart,
      );
      expect(v.disponibilite, DisponibiliteT10.indisponible,
          reason: 'La v2 REFUSE ce que la v1 acceptait. Le test échouerait '
              'sur la formule v1 : c\'est sa raison d\'être.');
    });

    test('T1.f — la frontière est EXACTE à la minute près', () {
      // 10 min 00 s ⇒ disponible (égalité admise).
      expect(
        calculerDisponibiliteT10(
          acquisLe: depart.subtract(const Duration(minutes: 10)),
          heureDepart: depart,
        ).disponibilite,
        DisponibiliteT10.disponible,
      );
      // 9 min 59 s ⇒ indisponible. Une seconde de moins suffit à basculer :
      // la condition n'est donc pas approchée.
      expect(
        calculerDisponibiliteT10(
          acquisLe: depart.subtract(const Duration(minutes: 9, seconds: 59)),
          heureDepart: depart,
        ).disponibilite,
        DisponibiliteT10.indisponible,
      );
    });
  });

  // ═══════════════════════════════════════════════════════════════════════
  group('T2 — L2-3.5 : information manquante ⇒ NULL, jamais true', () {
    test('T2.a — heure de départ inconnue ⇒ INDÉTERMINÉ, jamais disponible',
        () {
      final v = calculerDisponibiliteT10(
        acquisLe: DateTime.utc(2026, 6, 14, 13, 0),
        heureDepart: null,
      );
      expect(v.disponibilite, DisponibiliteT10.indetermine);
      expect(v.estDisponible, isFalse,
          reason: 'Une heure inconnue ne doit JAMAIS produire true.');
      expect(v.estIndetermine, isTrue);
      expect(v.valeurColonne, isNull,
          reason: 'NULL en base, et non 0 : l\'absence n\'est pas un refus.');
      expect(v.motif, contains('départ inconnue'));
    });

    test('T2.b — instant d\'acquisition inconnu ⇒ INDÉTERMINÉ', () {
      final v = calculerDisponibiliteT10(
        acquisLe: null,
        heureDepart: depart,
      );
      expect(v.disponibilite, DisponibiliteT10.indetermine);
      expect(v.valeurColonne, isNull);
    });

    test('T2.c — les DEUX inconnus ⇒ INDÉTERMINÉ, aucune invention', () {
      final v = calculerDisponibiliteT10(acquisLe: null, heureDepart: null);
      expect(v.disponibilite, DisponibiliteT10.indetermine);
      expect(v.valeurColonne, isNull);
      expect(v.margeMinutes, isNull);
    });

    test(
        'T2.d — ★ l\'heure COURANTE n\'est jamais substituée à un départ '
        'inconnu', () {
      // Si un repli sur l'horloge existait, le verdict pourrait devenir
      // disponible pour une acquisition ancienne. Il doit rester indéterminé.
      final v = calculerDisponibiliteT10(
        acquisLe: DateTime.utc(2026, 6, 14, 13, 0),
        heureDepart: null,
      );
      expect(v.estIndetermine, isTrue);
      expect(v.estDisponible, isFalse);
      // Aucune marge calculée : la substituer serait inventer un horaire.
      expect(v.margeMinutes, isNull,
          reason:
              'Une marge contre une heure inventée serait un chiffre faux.');
    });
  });

  // ═══════════════════════════════════════════════════════════════════════
  group('T3 — L2-3.6 : classements partiels, aucun sort inventé', () {
    final DateTime acquisTres = DateTime.utc(2026, 6, 14, 13, 0); // 60 min

    test('T3.a — classement 8/16 ⇒ PARTIEL, profondeur = 8', () {
      final q = qualifierClassementExterne(
        classement: <int>[3, 7, 1, 12, 5, 9, 14, 2],
        nombrePartants: 16,
        acquisLe: acquisTres,
        heureDepart: depart,
      );
      expect(q.etat, EtatClassementExterne.partiel);
      expect(q.profondeur, 8);
      expect(q.nombrePartants, 16);
      expect(q.estPartiel, isTrue);
    });

    test(
        'T3.b — ★ les 8 ABSENTS ne reçoivent AUCUNE valeur, ni bonne ni '
        'mauvaise', () {
      final q = qualifierClassementExterne(
        classement: <int>[3, 7, 1, 12, 5, 9, 14, 2],
        nombrePartants: 16,
        acquisLe: acquisTres,
        heureDepart: depart,
      );
      // Les cités ont un rang.
      expect(q.rangDe(3), 1);
      expect(q.rangDe(7), 2);
      expect(q.rangDe(2), 8);
      // Les absents rendent null — et SURTOUT pas un rang lointain.
      for (final absent in <int>[4, 6, 8, 10, 11, 13, 15, 16]) {
        expect(q.rangDe(absent), isNull,
            reason: 'Le cheval $absent est absent du classement : il ne doit '
                'recevoir AUCUNE information, fût-elle défavorable.');
        expect(q.estCite(absent), isFalse);
      }
      // Le nombre total d'entrées est EXACTEMENT la profondeur : aucune
      // entrée fantôme n'a été ajoutée pour compléter.
      expect(q.rangs.length, 8);
    });

    test('T3.c — classement 16/16 ⇒ COMPLET', () {
      final q = qualifierClassementExterne(
        classement: List<int>.generate(16, (i) => i + 1),
        nombrePartants: 16,
        acquisLe: acquisTres,
        heureDepart: depart,
      );
      expect(q.etat, EtatClassementExterne.complet);
      expect(q.profondeur, 16);
      expect(q.estPartiel, isFalse);
    });

    test('T3.d — absence de classement ⇒ INDISPONIBLE (état normal)', () {
      final q = qualifierClassementExterne(
        classement: null,
        nombrePartants: 16,
        acquisLe: acquisTres,
        heureDepart: depart,
      );
      expect(q.etat, EtatClassementExterne.indisponible);
      expect(q.profondeur, 0);
      expect(q.rangs, isEmpty);
    });

    test('T3.e — CLASSEMENT INVALIDE : doublon ⇒ rejeté EN ENTIER', () {
      final q = qualifierClassementExterne(
        classement: <int>[1, 2, 2, 3],
        nombrePartants: 16,
        acquisLe: acquisTres,
        heureDepart: depart,
      );
      expect(q.etat, EtatClassementExterne.invalide);
      expect(q.rangs, isEmpty,
          reason: 'Un classement invalide n\'est pas corrigé : il est rejeté.');
      expect(q.motifInvalidite, contains('deux fois'));
    });

    test('T3.f — CLASSEMENT INVALIDE : numéro hors champ', () {
      final q = qualifierClassementExterne(
        classement: <int>[1, 2, 17],
        nombrePartants: 16,
        acquisLe: acquisTres,
        heureDepart: depart,
      );
      expect(q.etat, EtatClassementExterne.invalide);
      expect(q.motifInvalidite, contains('hors champ'));
    });

    test('T3.g — CLASSEMENT INVALIDE : plus de rangs que de partants', () {
      final q = qualifierClassementExterne(
        classement: List<int>.generate(20, (i) => i + 1),
        nombrePartants: 16,
        acquisLe: acquisTres,
        heureDepart: depart,
      );
      expect(q.etat, EtatClassementExterne.invalide);
    });

    test('T3.h — TEMPORELLEMENT INDÉTERMINÉ : forme valide, départ inconnu',
        () {
      final q = qualifierClassementExterne(
        classement: <int>[1, 2, 3],
        nombrePartants: 16,
        acquisLe: acquisTres,
        heureDepart: null,
      );
      expect(q.etat, EtatClassementExterne.temporellementIndetermine);
      // Les rangs sont CONSERVÉS : la donnée n'est pas perdue, elle est
      // seulement non qualifiée temporellement.
      expect(q.profondeur, 3);
      expect(q.rangDe(1), 1);
    });

    test('T3.i — les CINQ états sont distincts et atteignables', () {
      final Set<EtatClassementExterne> vus = <EtatClassementExterne>{};
      vus.add(qualifierClassementExterne(
        classement: List<int>.generate(16, (i) => i + 1),
        nombrePartants: 16,
        acquisLe: acquisTres,
        heureDepart: depart,
      ).etat);
      vus.add(qualifierClassementExterne(
        classement: <int>[1, 2],
        nombrePartants: 16,
        acquisLe: acquisTres,
        heureDepart: depart,
      ).etat);
      vus.add(qualifierClassementExterne(
        classement: null,
        nombrePartants: 16,
        acquisLe: acquisTres,
        heureDepart: depart,
      ).etat);
      vus.add(qualifierClassementExterne(
        classement: <int>[1, 1],
        nombrePartants: 16,
        acquisLe: acquisTres,
        heureDepart: depart,
      ).etat);
      vus.add(qualifierClassementExterne(
        classement: <int>[1, 2],
        nombrePartants: 16,
        acquisLe: acquisTres,
        heureDepart: null,
      ).etat);
      expect(vus.length, 5,
          reason: 'Les cinq états doivent être distincts, pas confondus.');
    });
  });

  // ═══════════════════════════════════════════════════════════════════════
  group('T4 — L2-3.7 : ZÉRO requête réseau, zéro collecte supplémentaire', () {
    test('T4.a — ★ le calcul T−10 ne sollicite AUCUN transport réseau', () {
      // Le service É3 n'importe ni `http`, ni `HttpClient`, ni aucun client
      // réseau. Preuve par inspection de la surface publique : aucun argument
      // de calcul n'est un callback d'I/O, et la fonction est SYNCHRONE.
      //
      // Si une requête était émise, elle devrait passer par un canal
      // identifiable. On vérifie qu'aucun n'est disponible dans le service.
      final src =
          File('lib/services/lecture_externe_t0.dart').readAsStringSync();
      for (final interdit in <String>[
        'package:http',
        'HttpClient',
        'dart:io',
        'WebSocket',
        'dio',
      ]) {
        expect(src.contains(interdit), isFalse,
            reason: 'Le service É3 ne doit contenir aucune référence réseau '
                '(`$interdit`). Une collecte redondante serait introduite.');
      }
    });

    test(
        'T4.b — le calcul est SYNCHRONE (aucun Future, donc aucune I/O '
        'possible dans la décision)', () {
      // Un `Future` dans la décision ouvrirait la porte à une attente d'I/O.
      final v = calculerDisponibiliteT10(
        acquisLe: DateTime.utc(2026, 6, 14, 13, 45),
        heureDepart: depart,
      );
      // Si la fonction rendait un Future, cette affectation ne compilerait pas.
      final DisponibiliteT10 etat = v.disponibilite;
      expect(etat, DisponibiliteT10.disponible);
    });

    test(
        'T4.c — aucune écriture réseau : `conserver()` n\'est pas appelé par '
        'la qualification', () {
      final src =
          File('lib/services/lecture_externe_t0.dart').readAsStringSync();
      // La qualification d'un classement ne dépend pas du dépôt : elle prend
      // des valeurs déjà acquises en argument.
      expect(src.contains('qualifierClassementExterne'), isTrue);
      expect(src.contains('DepotPronosticsExternes'), isFalse,
          reason:
              'É3 ne relance pas une acquisition : il qualifie l\'existant.');
    });
  });

  // ═══════════════════════════════════════════════════════════════════════
  group('T5 — L2-3.8 : report de course, éligibilité RECALCULÉE', () {
    test(
        'T5.a — un report qui AVANCE le départ rend non éligible ce qui '
        'l\'était', () {
      final DateTime acquis = DateTime.utc(2026, 6, 14, 13, 40); // 20 min avant

      final VerdictT10 avant = calculerDisponibiliteT10(
        acquisLe: acquis,
        heureDepart: DateTime.utc(2026, 6, 14, 14, 0),
      );
      expect(avant.disponibilite, DisponibiliteT10.disponible);

      // Report : le départ passe à 13h45, soit 5 min APRÈS l'acquisition.
      final VerdictT10 apres = calculerDisponibiliteT10(
        acquisLe: acquis,
        heureDepart: DateTime.utc(2026, 6, 14, 13, 45),
      );
      expect(apres.disponibilite, DisponibiliteT10.indisponible,
          reason: 'Le verdict est RECALCULÉ contre le nouvel horaire. '
              'Un `true` figé serait un mensonge.');
    });

    test(
        'T5.b — un report qui RETARDE le départ rend éligible ce qui ne '
        'l\'était pas', () {
      final DateTime acquis = DateTime.utc(2026, 6, 14, 13, 55); // 5 min avant

      expect(
        calculerDisponibiliteT10(
          acquisLe: acquis,
          heureDepart: DateTime.utc(2026, 6, 14, 14, 0),
        ).disponibilite,
        DisponibiliteT10.indisponible,
      );

      expect(
        calculerDisponibiliteT10(
          acquisLe: acquis,
          heureDepart: DateTime.utc(2026, 6, 14, 15, 0),
        ).disponibilite,
        DisponibiliteT10.disponible,
        reason: 'Le report crée 65 min de marge : le verdict doit suivre.',
      );
    });

    test(
        'T5.c — la valeur FIGÉE n\'est jamais présentée comme la vérité du '
        'verrou', () {
      final DateTime acquis = DateTime.utc(2026, 6, 14, 13, 40);
      final VerdictT10 figee = calculerDisponibiliteT10(
        acquisLe: acquis,
        heureDepart: DateTime.utc(2026, 6, 14, 14, 0),
      );
      final VerdictT10 recalculee = calculerDisponibiliteT10(
        acquisLe: acquis,
        heureDepart: DateTime.utc(2026, 6, 14, 13, 45),
      );
      expect(figee.valeurColonne, 1);
      expect(recalculee.valeurColonne, 0,
          reason: 'La même acquisition, deux heures de départ : deux verdicts. '
              'La colonne figée ne peut donc pas faire foi seule.');
    });
  });

  // ═══════════════════════════════════════════════════════════════════════
  group('T6 — L2-3.9 : fuseaux horaires, hiver (+1) et été (+2)', () {
    test('T6.a — instant d\'ÉTÉ : la marge est exacte, pas décalée de +2 h',
        () {
      // 14h00 UTC le 14 juin = 16h00 à Paris (CEST, UTC+2).
      // Une acquisition à 13h45 UTC doit donner 15 min de marge — PAS 2h15.
      final VerdictT10 v = calculerDisponibiliteT10(
        acquisLe: DateTime.utc(2026, 6, 14, 13, 45),
        heureDepart: DateTime.utc(2026, 6, 14, 14, 0),
      );
      expect(v.margeMinutes, 15,
          reason: 'Une régression +2 h donnerait 135 min.');
      expect(v.disponibilite, DisponibiliteT10.disponible);
    });

    test('T6.b — instant d\'HIVER : la marge est exacte, pas décalée de +1 h',
        () {
      // 14h00 UTC le 14 décembre = 15h00 à Paris (CET, UTC+1).
      // Une acquisition à 13h45 UTC doit donner 15 min de marge — PAS 1h15.
      final VerdictT10 v = calculerDisponibiliteT10(
        acquisLe: DateTime.utc(2026, 12, 14, 13, 45),
        heureDepart: DateTime.utc(2026, 12, 14, 14, 0),
      );
      expect(v.margeMinutes, 15,
          reason: 'Une régression +1 h donnerait 75 min.');
      expect(v.disponibilite, DisponibiliteT10.disponible);
    });

    test('T6.c — l\'écart hiver/été ne change PAS un verdict de frontière', () {
      // 10 min pile dans les deux saisons : l'égalité est admise partout.
      for (final saison in <List<int>>[
        <int>[2026, 1, 14], // hiver
        <int>[2026, 7, 14], // été
      ]) {
        final DateTime d = DateTime.utc(saison[0], saison[1], saison[2], 14, 0);
        final VerdictT10 v = calculerDisponibiliteT10(
          acquisLe: d.subtract(const Duration(minutes: 10)),
          heureDepart: d,
        );
        expect(v.disponibilite, DisponibiliteT10.disponible,
            reason: 'Égalité T−10 admise en ${saison[1]}/${saison[0]}.');
        expect(v.margeMinutes, 10);
      }
    });

    test('T6.d — la comparaison porte sur l\'INSTANT, pas sur l\'heure murale',
        () {
      // Deux représentations du MÊME instant (une en UTC, une marquée locale)
      // doivent donner le MÊME verdict. Si le calcul comparait des heures
      // murales, elles divergeraient.
      final DateTime utc = DateTime.utc(2026, 6, 14, 14, 0);
      final DateTime memeInstantEnLocal = utc.toLocal();
      final VerdictT10 v = calculerDisponibiliteT10(
        acquisLe: utc.subtract(const Duration(minutes: 15)),
        heureDepart: memeInstantEnLocal,
      );
      expect(v.margeMinutes, 15,
          reason: 'Le même instant doit donner la même marge, quel que soit '
              'le marquage UTC/local.');
    });
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  PERSISTANCE — c56_reference_externe (L2-3.3, ARB-17)
  // ═══════════════════════════════════════════════════════════════════════
  group('P — L2-3.3 : persistance externe ARB-17', () {
    late Directory racine;
    late DepotSqlite depot;
    late DepotReferencesExternes refs;

    setUpAll(() {
      sqfliteFfiInit();
    });

    setUp(() async {
      SharedPreferences.setMockInitialValues(<String, Object>{});
      racine = Directory.systemTemp.createTempSync('l2_e3_');
      depot = DepotSqlite(
        chemin: '${racine.path}/pronostic.db',
        fabrique: databaseFactoryFfi,
      );
      await depot.ouvrir();
      refs = DepotReferencesExternes(depot);
      // Une ligne parente est REQUISE par la clé étrangère.
      await _insererPronosticParent(depot, 'pi_e3_1');
    });

    tearDown(() async {
      await depot.fermer();
      if (racine.existsSync()) racine.deleteSync(recursive: true);
    });

    Future<int> compterRefs() async {
      final l = await depot
          .requeteBrute('SELECT COUNT(*) AS n FROM c56_reference_externe');
      return (l.first['n'] as int?) ?? 0;
    }

    test('P.a — première acquisition : ÉCRITE, colonnes conformes', () async {
      final r = await refs.conserver(
        idPronosticInitial: 'pi_e3_1',
        auteur: 'DATAHIPPIQUE',
        classement: <int>[3, 7, 1, 12],
        acquisLe: DateTime.utc(2026, 6, 14, 13, 45),
        libelleSource: 'DATAHIPPIQUE',
        empreinteOrigine: 'emp_orig_1',
        heureDepart: depart,
        nombrePartants: 16,
      );
      expect(r.issue, IssueReferenceExterne.ecrite);
      expect(await compterRefs(), 1);

      final lignes = await depot.requeteBrute(
        'SELECT auteur, classement, disponible_avant_t10, marge_minutes, '
        'preuve_temporelle, acquis_le FROM c56_reference_externe',
      );
      expect(lignes.first['auteur'], 'DATAHIPPIQUE');
      expect(lignes.first['classement'], '3,7,1,12');
      expect(lignes.first['disponible_avant_t10'], 1);
      expect(lignes.first['marge_minutes'], 15);
      expect(lignes.first['preuve_temporelle'], 'acquisition_avant_t10');
      expect(lignes.first['acquis_le'], '2026-06-14T13:45:00.000Z');
    });

    test(
        'P.b — ★ DOUBLON TECHNIQUE : aucune seconde ligne, `acquis_le` '
        'd\'ORIGINE intact', () async {
      final DateTime premier = DateTime.utc(2026, 6, 14, 13, 45);
      await refs.conserver(
        idPronosticInitial: 'pi_e3_1',
        auteur: 'DATAHIPPIQUE',
        classement: <int>[3, 7, 1, 12],
        acquisLe: premier,
        libelleSource: 'DATAHIPPIQUE',
        empreinteOrigine: 'emp_o',
        heureDepart: depart,
      );

      // Même triplet, réacquis plus tard.
      final DateTime second = DateTime.utc(2026, 6, 14, 13, 52);
      final r = await refs.conserver(
        idPronosticInitial: 'pi_e3_1',
        auteur: 'DATAHIPPIQUE',
        classement: <int>[3, 7, 1, 12],
        acquisLe: second,
        libelleSource: 'DATAHIPPIQUE',
        empreinteOrigine: 'emp_o',
        heureDepart: depart,
      );

      expect(r.issue, IssueReferenceExterne.doublonTechnique);
      expect(await compterRefs(), 1,
          reason: 'La contrainte UNIQUE interdit deux lignes, et rien ne doit '
              'être ajouté pour contourner.');

      final lignes = await depot.requeteBrute(
        'SELECT acquis_le FROM c56_reference_externe',
      );
      expect(lignes.first['acquis_le'], '2026-06-14T13:45:00.000Z',
          reason: '★ AUCUN écrasement silencieux : la preuve temporelle '
              'd\'origine est CONSERVÉE. La seconde acquisition n\'apportait '
              'aucune information nouvelle.');
      expect(r.acquisLeConserve, premier);
    });

    test(
        'P.c — ★ CLASSEMENT DIFFÉRENT du même auteur ⇒ DEUX lignes '
        'distinctes (deux avis distincts)', () async {
      await refs.conserver(
        idPronosticInitial: 'pi_e3_1',
        auteur: 'DATAHIPPIQUE',
        classement: <int>[3, 7, 1, 12],
        acquisLe: DateTime.utc(2026, 6, 14, 13, 45),
        libelleSource: 'DATAHIPPIQUE',
        empreinteOrigine: 'e1',
        heureDepart: depart,
      );
      final r2 = await refs.conserver(
        idPronosticInitial: 'pi_e3_1',
        auteur: 'DATAHIPPIQUE',
        classement: <int>[7, 3, 12, 1], // ordre différent = avis différent
        acquisLe: DateTime.utc(2026, 6, 14, 13, 46),
        libelleSource: 'DATAHIPPIQUE',
        empreinteOrigine: 'e2',
        heureDepart: depart,
      );
      expect(r2.issue, IssueReferenceExterne.ecrite);
      expect(await compterRefs(), 2,
          reason: 'L\'ordre du classement est SIGNIFICATIF : [3,7,1,12] et '
              '[7,3,12,1] ne sont pas le même pronostic.');
    });

    test('P.d — ★ AUTEUR DIFFÉRENT ⇒ deux lignes (indépendance des sources)',
        () async {
      await refs.conserver(
        idPronosticInitial: 'pi_e3_1',
        auteur: 'DATAHIPPIQUE',
        classement: <int>[3, 7, 1, 12],
        acquisLe: DateTime.utc(2026, 6, 14, 13, 45),
        libelleSource: 'DATAHIPPIQUE',
        empreinteOrigine: 'e1',
        heureDepart: depart,
      );
      final r2 = await refs.conserver(
        idPronosticInitial: 'pi_e3_1',
        auteur: 'EQUIDIA',
        classement: <int>[3, 7, 1, 12],
        acquisLe: DateTime.utc(2026, 6, 14, 13, 45),
        libelleSource: 'PMU',
        empreinteOrigine: 'e2',
        heureDepart: depart,
      );
      expect(r2.issue, IssueReferenceExterne.ecrite);
      expect(await compterRefs(), 2,
          reason: 'Deux AUTEURS différents sont deux avis indépendants, même '
              'si le classement est identique.');
    });

    test('P.e — AVANT T−10 : disponible = 1', () async {
      await refs.conserver(
        idPronosticInitial: 'pi_e3_1',
        auteur: 'A',
        classement: <int>[1, 2],
        acquisLe: DateTime.utc(2026, 6, 14, 13, 30), // 30 min
        libelleSource: 'S',
        empreinteOrigine: 'e',
        heureDepart: depart,
      );
      final l = await depot.requeteBrute(
        'SELECT disponible_avant_t10, marge_minutes FROM c56_reference_externe',
      );
      expect(l.first['disponible_avant_t10'], 1);
      expect(l.first['marge_minutes'], 30);
    });

    test(
        'P.f — ★ APRÈS T−10 : disponible = 0, mais la donnée est '
        'CONSERVÉE (doctrine PMU)', () async {
      final r = await refs.conserver(
        idPronosticInitial: 'pi_e3_1',
        auteur: 'A',
        classement: <int>[1, 2],
        acquisLe: DateTime.utc(2026, 6, 14, 13, 55), // 5 min
        libelleSource: 'S',
        empreinteOrigine: 'e',
        heureDepart: depart,
      );
      // ★ L'acquisition N'EST PAS REFUSÉE. Seul le verdict est négatif.
      expect(r.issue, IssueReferenceExterne.ecrite,
          reason: 'Le verrouillage concerne le PRONOSTIC, pas l\'ACQUISITION. '
              'Une donnée tardive reste conservée et exploitable.');
      expect(await compterRefs(), 1);

      final l = await depot.requeteBrute(
        'SELECT disponible_avant_t10, preuve_temporelle '
        'FROM c56_reference_externe',
      );
      expect(l.first['disponible_avant_t10'], 0);
      expect(l.first['preuve_temporelle'], 'acquisition_apres_t10');
    });

    test(
        'P.g — ★ DÉPART INCONNU : disponible_avant_t10 = NULL en base, '
        'jamais 0 ni 1', () async {
      await refs.conserver(
        idPronosticInitial: 'pi_e3_1',
        auteur: 'A',
        classement: <int>[1, 2],
        acquisLe: DateTime.utc(2026, 6, 14, 13, 30),
        libelleSource: 'S',
        empreinteOrigine: 'e',
        heureDepart: null,
      );
      final l = await depot.requeteBrute(
        'SELECT disponible_avant_t10, marge_minutes, preuve_temporelle '
        'FROM c56_reference_externe',
      );
      expect(l.first['disponible_avant_t10'], isNull,
          reason: 'NULL est un ÉTAT, pas une absence de valeur à combler.');
      expect(l.first['marge_minutes'], isNull);
      expect(l.first['preuve_temporelle'], 'temporellement_indetermine');
    });

    test(
        'P.h — ★ CHANGEMENT D\'HEURE DE DÉPART : nouvelle acquisition UTILE, '
        'aucune écriture, `acquis_le` conservé', () async {
      final DateTime acquis = DateTime.utc(2026, 6, 14, 13, 40);
      await refs.conserver(
        idPronosticInitial: 'pi_e3_1',
        auteur: 'A',
        classement: <int>[1, 2],
        acquisLe: acquis,
        libelleSource: 'S',
        empreinteOrigine: 'e',
        heureDepart: depart, // 14h00
      );

      // Report : le départ passe à 13h45.
      final r = await refs.conserver(
        idPronosticInitial: 'pi_e3_1',
        auteur: 'A',
        classement: <int>[1, 2],
        acquisLe: DateTime.utc(2026, 6, 14, 13, 42),
        libelleSource: 'S',
        empreinteOrigine: 'e',
        heureDepart: DateTime.utc(2026, 6, 14, 13, 45),
      );

      expect(r.issue, IssueReferenceExterne.nouvelleAcquisitionUtile);
      expect(await compterRefs(), 1,
          reason: 'Aucune ligne ajoutée : la contrainte UNIQUE tient.');
      expect(r.acquisLeConserve, acquis,
          reason: '★ `acquis_le` n\'est PAS écrasé.');
    });

    test(
        'P.i — ★ la RELECTURE recalcule l\'éligibilité contre le nouvel '
        'horaire (report)', () async {
      final DateTime acquis = DateTime.utc(2026, 6, 14, 13, 40);
      await refs.conserver(
        idPronosticInitial: 'pi_e3_1',
        auteur: 'A',
        classement: <int>[1, 2],
        acquisLe: acquis,
        libelleSource: 'S',
        empreinteOrigine: 'e',
        heureDepart: depart,
      );

      // Sans report : 20 min de marge ⇒ disponible.
      final avant = await refs.relire(idPronosticInitial: 'pi_e3_1');
      expect(avant.first['disponible_avant_t10'], 1);
      expect(avant.first['disponible_avant_t10_fige'], 1);

      // Avec report à 13h45 : 5 min ⇒ PLUS disponible, bien que la colonne
      // figée dise encore 1. La VÉRITÉ est le recalcul.
      final apres = await refs.relire(
        idPronosticInitial: 'pi_e3_1',
        heureDepartCourante: DateTime.utc(2026, 6, 14, 13, 45),
      );
      expect(apres.first['disponible_avant_t10_fige'], 1,
          reason: 'La valeur d\'écriture reste consultable pour l\'audit.');
      expect(apres.first['disponible_avant_t10'], 0,
          reason: '★ Le verdict RECALCULÉ fait foi pour le verrou.');
      expect(apres.first['disponibilite_recalculee'], 'indisponible');
    });

    test('P.j — PERSISTANCE : la ligne survit à une fermeture/réouverture',
        () async {
      await refs.conserver(
        idPronosticInitial: 'pi_e3_1',
        auteur: 'A',
        classement: <int>[5, 4, 3],
        acquisLe: DateTime.utc(2026, 6, 14, 13, 30),
        libelleSource: 'S',
        empreinteOrigine: 'e',
        heureDepart: depart,
      );
      await depot.fermer();

      depot = DepotSqlite(
        chemin: '${racine.path}/pronostic.db',
        fabrique: databaseFactoryFfi,
      );
      await depot.ouvrir();
      final refs2 = DepotReferencesExternes(depot);

      final l = await refs2.relire(idPronosticInitial: 'pi_e3_1');
      expect(l.length, 1);
      expect(l.first['classement'], '5,4,3');
      expect(l.first['acquis_le'], '2026-06-14T13:30:00.000Z');
    });

    test('P.k — REFUS : identifiant, auteur ou classement manquant', () async {
      expect(
        (await refs.conserver(
          idPronosticInitial: '',
          auteur: 'A',
          classement: <int>[1],
          acquisLe: DateTime.utc(2026, 6, 14, 13, 0),
          libelleSource: 'S',
          empreinteOrigine: 'e',
        ))
            .issue,
        IssueReferenceExterne.refusee,
      );
      expect(
        (await refs.conserver(
          idPronosticInitial: 'pi_e3_1',
          auteur: '   ',
          classement: <int>[1],
          acquisLe: DateTime.utc(2026, 6, 14, 13, 0),
          libelleSource: 'S',
          empreinteOrigine: 'e',
        ))
            .issue,
        IssueReferenceExterne.refusee,
      );
      expect(
        (await refs.conserver(
          idPronosticInitial: 'pi_e3_1',
          auteur: 'A',
          classement: const <int>[],
          acquisLe: DateTime.utc(2026, 6, 14, 13, 0),
          libelleSource: 'S',
          empreinteOrigine: 'e',
        ))
            .issue,
        IssueReferenceExterne.refusee,
      );
      expect(await compterRefs(), 0);
    });

    test('P.l — ★ CONTRAINTE UNIQUE intacte dans le schéma réel', () async {
      // La contrainte n'a pas été modifiée : elle est TOUJOURS
      // (id_pronostic_initial, auteur, classement), SANS acquis_le.
      final sql = await depot.requeteBrute(
        "SELECT sql FROM sqlite_master WHERE type='table' "
        "AND name='c56_reference_externe'",
      );
      final ddl = '${sql.first['sql']}';
      expect(
          ddl, contains('UNIQUE (id_pronostic_initial, auteur, classement)'));
      expect(ddl.contains('acquis_le, classement'), isFalse,
          reason: 'Aucune migration structurelle n\'a été engagée.');
      // Les index déclarés existent.
      final idx = await depot.requeteBrute(
        "SELECT name FROM sqlite_master WHERE type='index' "
        "AND tbl_name='c56_reference_externe' AND name LIKE 'idx_%'",
      );
      expect(idx.length, 2);
    });
  });

  // ═══════════════════════════════════════════════════════════════════════
  group('N — intégrité : aucune contamination, aucune activation', () {
    /// Code EFFECTIF du service, commentaires retirés.
    ///
    /// ★ Nécessaire : le service documente longuement ce qu'il n'active PAS.
    ///   Chercher un mot interdit dans le texte brut trouverait ces
    ///   commentaires — ce serait une mesure fausse, pas un défaut du code.
    ///   On n'inspecte donc que les lignes qui ne sont ni `//` ni `///` ni
    ///   dans un bloc `/* */`.
    String codeEffectif() {
      final lignes =
          File('lib/services/lecture_externe_t0.dart').readAsLinesSync();
      final out = <String>[];
      var dansBloc = false;
      for (final l in lignes) {
        final t = l.trim();
        if (dansBloc) {
          if (t.contains('*/')) dansBloc = false;
          continue;
        }
        if (t.startsWith('/*')) {
          if (!t.contains('*/')) dansBloc = true;
          continue;
        }
        if (t.startsWith('//')) continue;
        final i = l.indexOf('//');
        out.add(i >= 0 ? l.substring(0, i) : l);
      }
      return out.join('\n');
    }

    test('N.a — ★ É3 n\'active AUCUNE influence mathématique', () {
      final src = codeEffectif();
      for (final interdit in <String>[
        'ia_pronostic_engine',
        'scoreIA',
        'poidsEffectifs',
        'apprentissage',
        '_normaliserScores',
        'Importori',
      ]) {
        expect(src.contains(interdit), isFalse,
            reason: 'É3 collecte et qualifie. Il ne doit toucher à AUCUN '
                'score, poids, calibration ni apprentissage (`$interdit`).');
      }
      // Le seul import est le dépôt, nécessaire pour CONSERVER — pas pour
      // calculer un score.
      expect(src.contains("import '../data/connaissances"), isTrue);
      expect(src.contains('dart:io'), isFalse,
          reason: 'Aucune entrée/sortie : aucune collecte possible.');
    });

    test('N.b — les constantes gelées sont inchangées', () {
      final src = codeEffectif();
      // La seule constante temporelle introduite est T−10.
      expect(src.contains('kFenetreVerrouillageT10'), isTrue);
      expect(src.contains('Duration(minutes: 10)'), isTrue);
      // La tolérance de publication d'É1-É2 n'est NI lue NI redéfinie dans
      // le code effectif : elle ne doit pas entrer dans la preuve.
      expect(src.contains('kTolerancePublication'), isFalse,
          reason: 'La tolérance de 2 min concerne la publication DÉCLARÉE.');
      expect(src.contains('Duration(minutes: 2)'), isFalse,
          reason: 'Aucune fenêtre de 2 min ne doit exister dans É3.');
    });
  });
}

/// Insère une ligne `c56_pronostic_initial` minimale, exigée par la clé
/// étrangère de `c56_reference_externe`.
///
/// ⚠️ Aucun score, aucun paramètre : cette ligne n'est qu'un PARENT
///    structurel. Elle ne sert pas à vérifier T₀ (déjà clos en É2).
Future<void> _insererPronosticParent(DepotSqlite depot, String id) async {
  await depot.executerSqlParametre(
    'INSERT INTO c56_pronostic_initial '
    '(id, cle_course, cle_identite, empreinte, instant_t0, heure_depart, '
    ' discipline, discipline_normalisee, nombre_partants, numeros_analyses, '
    ' arrivee_groupes, arrivee_definitive, statut_course, version_moteur, '
    ' version_schema, contenu, version_contenu, cree_le) '
    'VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)',
    <Object?>[
      id,
      'co_e3_test',
      'ci_e3_test',
      'emp_e3_test_$id',
      '2026-06-14T13:00:00.000Z',
      '2026-06-14T14:00:00.000Z',
      'Trot Attelé',
      'trot_attele',
      16,
      '[]',
      null,
      null,
      null,
      'moteur_test',
      6,
      '{}',
      't0-v1',
      '2026-06-14T13:00:00.000Z',
    ],
  );
}
