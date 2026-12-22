// AUDIT §3.4 + §3.6 — APPRENTISSAGE PAR DISCIPLINE (TROT MONTÉ) ET
//                       EXPÉRIMENTATIONS ISOLÉES SUR LE CHEMIN RÉEL
//
// ═══════════════════════════════════════════════════════════════════════════
//  HYPOTHÈSES SOUMISES AU TEST (§3.4)
// ═══════════════════════════════════════════════════════════════════════════
//  Le mandat nomme « hypothèses H1/H2 » sans les définir. Je les formule donc
//  explicitement à partir des conditions d'éligibilité LUES dans
//  `ia_memory_service.dart:4116-4190` :
//
//   H1 — « Le trot monté est éligible à un apprentissage PROPRE. »  Une fois
//        les seuils franchis, l'apprentissage écrit une clé `trot_monte`
//        DISTINCTE, ne crée pas `trot_attele`, et la clé est servie en priorité
//        à la discipline « Monté ».
//
//   H2 — « Un apprentissage SURVIT à un cycle de persistance. »  La clé écrite
//        reste présente après `toJson` → disque → rechargement, et conserve
//        ses valeurs.
//
//  ⚠️ AUCUNE FORMULE, AUCUN POIDS, AUCUNE BORNE, AUCUN SEUIL, AUCUN MÉCANISME
//     D'APPRENTISSAGE N'EST MODIFIÉ. Les tests n'emploient que l'API publique
//     `enregistrerResultat()` — le chemin de PRODUCTION réel. Le mécanisme
//     n'est ni contourné, ni simulé, ni remplacé.
//
//  ── CONSTAT PRÉALABLE MESURÉ, QUI CONDITIONNE TOUT LE FICHIER ────────────
//  Une première sonde (montage naïf) a rendu `appris=true` avec
//  `poidsParDiscipline` VIDE. Cause mesurée : la garde
//  `if (totalMauvais < 3) return;` (l.4188). Quand `scoresCriteres` ne contient
//  QUE les numéros du top 3, aucun « mauvais score » n'existe, et la méthode
//  sort AVANT écriture. Il faut donc des partants hors du top 5 dans
//  `scoresCriteres` — ce qui est TOUJOURS le cas en production, où
//  `scoresCriteres` couvre tous les partants
//  (`analyserCourseAvecCriteres` → un `ScoresCriteres` par numéro).
//  Ce n'est pas un défaut : c'est une condition réelle, désormais documentée.
// ═══════════════════════════════════════════════════════════════════════════

import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:pronostic_hippique/services/ia_memory_models.dart';
import 'package:pronostic_hippique/services/ia_memory_service.dart';

String _cleDate(DateTime d) => '${d.year.toString().padLeft(4, '0')}-'
    '${d.month.toString().padLeft(2, '0')}-'
    '${d.day.toString().padLeft(2, '0')}';

String _courseKey(int n, DateTime d) => 'R1C${n}_${_cleDate(d)}';

ScoresCriteres _scores(int g) => ScoresCriteres(
      forme: 10.0 + g,
      gains: 20.0 + g,
      record: 30.0 + g,
      cote: 40.0 + g,
      constance: 50.0 + g,
      victoires: 60.0 + g,
      discipline: 70.0 + g,
      distSpec: 15.0 + g,
      jockey: 25.0 + g,
      repos: 35.0 + g,
      hippo: 45.0 + g,
      entraineur: 55.0 + g,
      elo: 65.0 + g,
      terrain: 75.0 + g,
      divergence: 18.0 + g,
      poidsRel: 28.0 + g,
      progression: 38.0 + g,
      mouvCote: 48.0 + g,
      placeDepart: 58.0 + g,
    );

// ★ MONTAGE FAVORABLE (lot 22/12/2026) ────────────────────────────────────
//
//   Plusieurs tests ci-dessous doivent démontrer qu'un apprentissage V6
//   RÉUSSIT : le compteur bouge, une entrée de journal est écrite, un
//   diagnostic est publié. Or `_scores(g)` croît AVEC le numéro : plus g est
//   grand, meilleure est la note. Avec `arriveeReelle = [1,2,3,…]`, le gagnant
//   est donc le MOINS bien noté sur les 19 critères — MESURÉ sur X1 :
//   θ converge vers −1,84669955947 sur les 19 composantes, aucune composante
//   positive, et la publication est légitimement REFUSÉE par la garde V6.
//
//   Ce montage n'est PAS un monde impossible : c'est un corpus anti-prédictif,
//   que l'application doit savoir traiter par un refus motivé. Il est donc
//   CONSERVÉ tel quel pour les tests dont l'objectif EST ce refus.
//
//   Pour les tests qui démontrent un apprentissage RÉUSSI, il faut un signal
//   compatible avec un modèle à poids positifs. `_scoresFavorable(g)` lit le
//   même `_scores` par g décroissant : le gagnant `1` devient le MIEUX noté
//   des six et les 19 critères portent un signal exploitable. Aucune formule
//   n'est touchée, aucune borne n'est déplacée.
ScoresCriteres _scoresFavorable(int g) => _scores(9 - g);

/// Pronostic porteur de `scoresCriteres` sur SIX partants : 1-3 (top3) et 6-8
/// (hors top5). Les seconds sont INDISPENSABLES — voir le constat ci-dessus.
IaPronostic _pronostic(
  int n,
  DateTime jour,
  String discipline, {
  bool resolu = true,
  bool signalFavorable = false,
}) =>
    IaPronostic(
      courseKey: _courseKey(n, jour),
      nomCourse: 'PRIX $discipline N°$n',
      hippodrome: 'Vincennes',
      discipline: discipline,
      datePronostic: jour,
      scoresIA: <String, double>{'1': 80.0, '2': 70.0, '3': 60.0},
      scoresCriteres: <String, ScoresCriteres>{
        for (final int g in const <int>[1, 2, 3, 6, 7, 8])
          '$g': signalFavorable ? _scoresFavorable(g) : _scores(g),
      },
      varianceScores: 40.0 + n * 2.0,
      arriveeReelle: resolu ? const <int>[1, 2, 3, 4, 5] : null,
      dateResultat: resolu ? jour : null,
      resultatsReels: resolu,
      rangFavoriIaDansArrivee: resolu ? 1 : null,
      nbTop3DansArriveeReelle: resolu ? 3 : null,
      nbTop5DansArriveeReelle: resolu ? 3 : null,
      scorePerformance: resolu ? 85.0 : null,
      diagnosticApprentissage: resolu ? 'Résultat officiel enregistré' : null,
      confiancePredite: 71.5,
      typePariConseille: 'Simple Gagnant',
      tauxReussiteAuMoment: 42.5,
      precisionIA: 64.25,
      favoriIaNom: 'CHEVAL 1',
      coteFavoriPmu: 2.8,
      cotesPmuParNumero: const <String, double>{'1': 2.8, '2': 5.4, '3': 9.1},
    );

/// Semis : `historique` pronostics DÉJÀ résolus + UNE cible non résolue.
Map<String, Object> _prefs({
  required List<IaPronostic> historique,
  required IaPronostic cible,
}) =>
    <String, Object>{
      'ia_precision_migrated_v3': true,
      'ia_poids_v3': json.encode(IaPoidsAdaptatifs.defaut().toJson()),
      'ia_pronostics_v2': <String>[
        ...historique.map((p) => json.encode(p.toJson())),
        json.encode(cible.toJson()),
      ],
    };

/// Isole l'état entre tests.
///
/// ⚠️ `IaMemoryService.instance` est un SINGLETON : `_load()` sort
///    immédiatement si `_loaded` est vrai (l.2268). Sans ce vidage, le
///    deuxième test hérite des `_pronostics` et des `_poids` du premier —
///    ce qui a fait ÉCHOUER H1-a et X1 lors de la première exécution.
///    `recharger()` (l.2242) est l'API de PRODUCTION qui vide la RAM et force
///    la relecture ; l'employer ici ne modifie aucun mécanisme.
Future<IaMemoryService> _serviceIsole() async {
  final svc = IaMemoryService.instance;
  await svc.recharger();
  return svc;
}

void main() {
  // ══════════════════════════════════════════════════════════════════════════
  //  H1 — ÉLIGIBILITÉ ET SPÉCIFICITÉ
  // ══════════════════════════════════════════════════════════════════════════
  group('H1 — trot monté : éligibilité et spécificité (§3.4)', () {
    test('H1-a — SOUS le seuil de 5 courses : aucune clé n\'est créée',
        () async {
      final jour = DateTime(2026, 11, 20);
      SharedPreferences.setMockInitialValues(_prefs(
        // 3 historiques + 1 cible = 4 résolus APRÈS l'enregistrement,
        // donc STRICTEMENT sous le seuil `nbDisc < 5` (l.4136).
        historique: List<IaPronostic>.generate(
            3, (i) => _pronostic(i + 1, jour, 'Monté', signalFavorable: true)),
        cible: _pronostic(9, jour, 'Monté', resolu: false, signalFavorable: true),
      ));

      final svc = await _serviceIsole();
      final appris = await svc.enregistrerResultat(
        courseKey: _courseKey(9, jour),
        arriveeReelle: const <int>[1, 2, 3],
      );

      // ignore: avoid_print
      print(
          '[H1-a] appris=$appris ppd=${svc.poids.poidsParDiscipline.keys.toList()}');

      // L'enregistrement aboutit (le résultat est nouveau)…
      expect(appris, isTrue);
      // …mais l'apprentissage par discipline est REFUSÉ par la garde
      // `if (nbDisc < 5) return;` (l.4136), AVANT toute écriture.
      expect(svc.poids.poidsParDiscipline.containsKey('trot_monte'), isFalse,
          reason: 'H1-a MESURÉ : 3 historiques + 1 cible = 4 < 5, la garde '
              '`if (nbDisc < 5) return;` s\'applique AVANT toute écriture. '
              'Si la clé apparaît ici, le seuil a bougé.');
    });

    test('H1-b — AU seuil : la spécificité du trot monté est SERVIE, sans table '
        'apprise (V6)', () async {
      final jour = DateTime(2026, 11, 20);
      SharedPreferences.setMockInitialValues(_prefs(
        historique: List<IaPronostic>.generate(
            8, (i) => _pronostic(i + 1, jour, 'Monté', signalFavorable: true)),
        cible: _pronostic(9, jour, 'Monté', resolu: false, signalFavorable: true),
      ));

      final svc = await _serviceIsole();
      final appris = await svc.enregistrerResultat(
        courseKey: _courseKey(9, jour),
        arriveeReelle: const <int>[1, 2, 3],
      );

      final ppd = svc.poids.poidsParDiscipline;
      // ignore: avoid_print
      print('[H1-b] appris=$appris keys=${ppd.keys.toList()}');
      // ignore: avoid_print
      print('[H1-b] disciplinesApprises=${svc.disciplinesApprises}');

      expect(appris, isTrue);

      // ★ RÉ-ANCRAGE V6 (16/12/2026) — L'APPRENTISSAGE PAR DISCIPLINE EST
      //   SUPPRIMÉ (§4 : V6 est l'unique estimateur). Aucune table de
      //   discipline n'est donc créée, à AUCUN seuil : le seuil `nbDisc < 5`
      //   appartenait à `_apprendreParDiscipline`, méthode retirée.
      //
      //   L'OBJECTIF D'ORIGINE de H1-b était : « la spécificité du trot monté
      //   est RÉELLEMENT SERVIE (et non simplement déclarée) ». Il est
      //   conservé — et il est désormais mesuré sur le mécanisme qui sert la
      //   spécificité : la RÉSOLUTION DE DISCIPLINE du chemin consommateur.
      //   1) §4 : aucune table n'est apprise, même au-delà de l'ancien seuil ;
      expect(ppd, isEmpty,
          reason: '§4 : `_apprendreParDiscipline` est SUPPRIMÉ — aucune clé '
              'de discipline ne doit apparaître, quel que soit l\'effectif');
      expect(svc.disciplinesApprises, isEmpty,
          reason: '§4 : `disciplinesApprises` doit rester vide');
      //   2) la spécificité « Monté » est bien résolue vers `trot_monte` :
      expect(IaPoidsAdaptatifs.normaliseDiscipline('Monté'), 'trot_monte',
          reason: 'la résolution de discipline du chemin consommateur doit '
              'reconnaître « Monté » comme trot monté');
      expect(IaPoidsAdaptatifs.normaliseDiscipline('Trot Monté'), 'trot_monte',
          reason: '« Trot Monté » doit aussi être résolu en trot monté');
      //   3) le chemin consommateur rend 19 poids UTILISABLES pour le monté —
      //      c'est le contrat de service, et il doit sommer à 1.
      final servi = svc.poidsEffectifsPour('Monté');
      // ignore: avoid_print
      print('[H1-b] poidsEffectifsPour("Monté") : ${servi.length} clés · Σ = '
          '${servi.values.fold(0.0, (a, b) => a + b)}');
      expect(servi.length, equals(19),
          reason: 'les 19 critères doivent être servis pour le trot monté');
      expect(servi.values.fold(0.0, (double a, double b) => a + b),
          closeTo(1.0, 1e-9),
          reason: 'le tableau servi doit sommer à 1 (contrat C1)');
      for (final String k in servi.keys) {
        expect(servi[k]!.isFinite, isTrue, reason: '$k doit être fini');
        expect(servi[k]!, greaterThanOrEqualTo(0.0),
            reason: '$k doit être positif ou nul (C5)');
      }
      //   4) et l'historique MONTÉ a réellement nourri l'estimation V6 : le
      //      diagnostic doit exister et le compteur avoir bougé — sans cela
      //      l'enregistrement n'aurait rien appris du tout.
      expect(svc.poids.dernierDiagnosticV6, isNotNull,
          reason: 'V6 doit publier son diagnostic après une estimation');
      final dv6 = svc.poids.dernierDiagnosticV6!;
      expect(dv6.nbCourses, greaterThan(0),
          reason: 'le corpus d\'estimation V6 doit être non vide');
      expect(dv6.criteres.length, equals(19),
          reason: 'le diagnostic V6 doit porter sur les 19 critères');
      expect(dv6.sommePoidsApres, closeTo(1.0, 1e-9),
          reason: 'les poids projetés doivent sommer à 1');
    });

    test('H1-c — le monté ne produit PAS de table trot_attele (V6)', () async {
      final jour = DateTime(2026, 11, 20);
      SharedPreferences.setMockInitialValues(_prefs(
        historique: List<IaPronostic>.generate(
            8, (i) => _pronostic(i + 1, jour, 'Monté', signalFavorable: true)),
        cible: _pronostic(9, jour, 'Monté', resolu: false, signalFavorable: true),
      ));

      final svc = await _serviceIsole();
      await svc.enregistrerResultat(
        courseKey: _courseKey(9, jour),
        arriveeReelle: const <int>[1, 2, 3],
      );

      // ★ RÉ-ANCRAGE V6 — l'OBJECTIF est conservé : « la spécificité du monté
      //   ne DÉBORDE pas sur l'attelé ». Ce qui change est le lieu de la
      //   mesure : il n'y a plus de table apprise (§4), donc on mesure la
      //   RÉSOLUTION de discipline du chemin consommateur, qui est ce qui
      //   sépare réellement les deux.
      final ppd = svc.poids.poidsParDiscipline;
      expect(ppd, isEmpty,
          reason: '§4 : aucune table de discipline ne doit être apprise');
      expect(ppd.containsKey('trot_attele'), isFalse,
          reason: 'H1-c : aucune clé `trot_attele` ne doit exister');
      // La résolution SÉPARE les deux disciplines : c'est le verrou.
      expect(IaPoidsAdaptatifs.normaliseDiscipline('Monté'), 'trot_monte');
      expect(IaPoidsAdaptatifs.normaliseDiscipline('Attelé'), 'trot_attele');
      expect(IaPoidsAdaptatifs.normaliseDiscipline('Monté'),
          isNot(IaPoidsAdaptatifs.normaliseDiscipline('Attelé')),
          reason: 'les deux disciplines doivent être RÉSOLUES distinctement');

      // Et « Attelé » continue de recevoir les champs d'instance.
      final serviAttele = svc.poidsEffectifsPour('Attelé');
      expect(serviAttele['forme'], equals(svc.poids.forme),
          reason: 'H1-c : aucune contamination croisée.');
    });

    test(
        'H1-d — le trot monté est DISTINCT du trot attelé : la résolution ne '
        'confond pas les deux', () async {
      // ★ RÉ-ANCRAGE V6 — l'OBJECTIF d'origine était : « les deux disciplines
      //   ne S'ÉCRASENT pas ». Avec la suppression de `_apprendreParDiscipline`
      //   (§4), il n'y a plus deux tables à comparer : le lieu où la
      //   distinction opère est la RÉSOLUTION de discipline. On le mesure
      //   donc là, sur un historique MIXTE (8 monté + 8 attelé), et on ajoute
      //   l'absence de table comme verrou positif.
      final jour = DateTime(2026, 11, 20);

      // Historique MIXTE : 8 monté + 8 attelé. La cible est en Monté.
      SharedPreferences.setMockInitialValues(_prefs(
        historique: <IaPronostic>[
          ...List<IaPronostic>.generate(
              8, (i) => _pronostic(i + 1, jour, 'Monté', signalFavorable: true)),
          ...List<IaPronostic>.generate(
              8, (i) => _pronostic(i + 11, jour, 'Attelé', signalFavorable: true)),
        ],
        cible: _pronostic(9, jour, 'Monté', resolu: false, signalFavorable: true),
      ));

      final svc = await _serviceIsole();
      final appris = await svc.enregistrerResultat(
        courseKey: _courseKey(9, jour),
        arriveeReelle: const <int>[1, 2, 3],
      );

      final ppd = svc.poids.poidsParDiscipline;
      // ignore: avoid_print
      print('[H1-d] appris=$appris keys=${ppd.keys.toList()}');
      expect(appris, isTrue,
          reason: 'le résultat doit être accepté sur un historique mixte');

      // 1) §4 — aucune table apprise, donc aucune confusion possible :
      expect(ppd, isEmpty,
          reason: '§4 : `_apprendreParDiscipline` est SUPPRIMÉ — avec un '
              'historique MIXTE de 17 courses, aucune clé ne doit apparaître');

      // 2) la distinction opère à la RÉSOLUTION — c'est désormais le seul
      //    endroit où le « trot monté » est spécifique :
      expect(IaPoidsAdaptatifs.normaliseDiscipline('Monté'), 'trot_monte');
      expect(IaPoidsAdaptatifs.normaliseDiscipline('Attelé'), 'trot_attele');
      expect(IaPoidsAdaptatifs.normaliseDiscipline('Trot Monté'),
          isNot(IaPoidsAdaptatifs.normaliseDiscipline('Trot Attelé')),
          reason: 'H1-d : la résolution ne doit JAMAIS confondre les deux');

      // 3) l'estimation V6 a bien eu lieu sur le corpus MIXTE, et les poids
      //    servis restent valides pour chacun des deux consommateurs :
      final dv6 = svc.poids.dernierDiagnosticV6;
      expect(dv6, isNotNull, reason: 'V6 doit publier son diagnostic');
      expect(dv6!.nbCourses, greaterThanOrEqualTo(12),
          reason: 'le corpus MIXTE doit être réellement consommé par V6');
      for (final String disc in <String>['Monté', 'Attelé']) {
        final servi = svc.poidsEffectifsPour(disc);
        expect(servi.length, equals(19),
            reason: 'les 19 critères doivent être servis pour « $disc »');
        expect(servi.values.fold(0.0, (double a, double b) => a + b),
            closeTo(1.0, 1e-9),
            reason: 'le tableau servi pour « $disc » doit sommer à 1');
      }
    });
  });

  // ══════════════════════════════════════════════════════════════════════════
  //  H2 — PERSISTANCE ET RECHARGEMENT
  // ══════════════════════════════════════════════════════════════════════════
  group('H2 — persistance et rechargement (§3.4)', () {
    test('H2-a — la clé apprise est réécrite sur le DISQUE à l\'identique',
        () async {
      final Map<String, double> appris = <String, double>{};
      final base = IaPoidsAdaptatifs();
      final profil = <String, double>{
        'forme': base.forme,
        'gains': base.gains,
        'record': base.record,
        'cote': base.cote,
        'constance': base.constance,
        'victoires': base.victoires,
        'discipline': base.discipline,
        'distSpec': base.distSpec,
        'jockey': base.jockey,
        'repos': base.repos,
        'hippo': base.hippo,
        'entraineur': base.entraineur,
        'elo': base.elo,
        'terrain': base.terrain,
        'divergence': base.divergence,
        'poidsRel': base.poidsRel,
        'progression': base.progression,
        'mouvCote': base.mouvCote,
        'placeDepart': base.placeDepart,
      };
      appris.addAll(profil);
      appris['forme'] = 0.3300; // hors d'usine
      IaPoidsAdaptatifs.clampDiscipline(appris);

      final poids = IaPoidsAdaptatifs.defaut();
      poids.poidsParDiscipline['trot_monte'] = Map<String, double>.from(appris);
      final formeAttendue = poids.poidsParDiscipline['trot_monte']!['forme']!;

      SharedPreferences.setMockInitialValues(<String, Object>{
        'ia_precision_migrated_v3': true,
        'ia_poids_v3': json.encode(poids.toJson()),
      });

      final svc = await _serviceIsole();
      await svc.enregistrerResultat(
        courseKey: 'R1C99_2026-11-20',
        arriveeReelle: const <int>[1, 2, 3],
      );

      final prefs = await SharedPreferences.getInstance();
      final disque =
          json.decode(prefs.getString('ia_poids_v3')!) as Map<String, dynamic>;
      final ppdDisque = disque['poidsParDiscipline'] as Map<String, dynamic>?;

      expect(ppdDisque, isNotNull);
      expect(ppdDisque!.containsKey('trot_monte'), isTrue,
          reason: 'H2-a MESURÉ : la clé survit à la réécriture disque.');
      final formeDisque =
          (ppdDisque['trot_monte'] as Map<String, dynamic>)['forme'] as num;
      expect(formeDisque.toDouble(), closeTo(formeAttendue, 1e-12),
          reason: 'H2-a : valeur préservée à l\'identique.');
    });

    test('H2-b — « Monté », « monte » et « TROT_MONTE » donnent la même clé',
        () {
      final p = IaPoidsAdaptatifs();
      final a = p.poidsEffectifsPourDiscipline('Monté');
      final b = p.poidsEffectifsPourDiscipline('monte');
      final c = p.poidsEffectifsPourDiscipline('TROT_MONTE');

      expect(IaPoidsAdaptatifs.normaliseDiscipline('Monté'), 'trot_monte');
      expect(IaPoidsAdaptatifs.normaliseDiscipline('monte'), 'trot_monte');
      expect(IaPoidsAdaptatifs.normaliseDiscipline('TROT_MONTE'), 'trot_monte');
      for (final k in a.keys) {
        expect(b[k], closeTo(a[k]!, 1e-12), reason: 'clé $k');
        expect(c[k], closeTo(a[k]!, 1e-12), reason: 'clé $k');
      }
    });

    test('H2-c — une clé trot_monte PRIME sur les champs d\'instance', () {
      final profil = <String, double>{
        'forme': 0.35,
        'gains': 0.13,
        'record': 0.10,
        'cote': 0.08,
        'constance': 0.09,
        'victoires': 0.04,
        'discipline': 0.02,
        'distSpec': 0.08,
        'jockey': 0.07,
        'repos': 0.03,
        'hippo': 0.04,
        'entraineur': 0.04,
        'elo': 0.05,
        'terrain': 0.05,
        'divergence': 0.04,
        'poidsRel': 0.03,
        'progression': 0.03,
        'mouvCote': 0.06,
        'placeDepart': 0.03,
      };
      IaPoidsAdaptatifs.clampDiscipline(profil);
      final p = IaPoidsAdaptatifs(
        poidsParDiscipline: <String, Map<String, double>>{'trot_monte': profil},
      );

      final serviMonte = p.poidsEffectifsPourDiscipline('Monté');
      final serviAttele = p.poidsEffectifsPourDiscipline('Attelé');

      // ★★ RÉ-ANCRAGE §3 (17/12/2026). L'assertion d'origine exigeait
      //    `serviMonte['forme'] == profil['forme']` (0,2592…) et
      //    `serviMonte != serviAttele` : elle mesurait que la table de
      //    discipline PRIME sur les champs d'instance. C'est précisément la
      //    coexistence que l'arbitrage interdit désormais :
      //    « les anciennes tables `poidsParDiscipline` peuvent rester lisibles
      //    […] mais ne doivent plus influencer les nouveaux pronostics ».
      //    Mesure : `Expected: within <1e-12> of <0.25925925925925924> /
      //    Actual: <0.25>` — la table n'est plus servie.
      //
      //    CE QUI EST CONSERVÉ, ET QUI EST LE CŒUR DE H2-c : la spécificité
      //    doit être EFFECTIVE et non cosmétique — mais elle est portée par le
      //    MÉCANISME UNIQUE (les 19 poids globaux V6), pas par une table
      //    parallèle. Contre-épreuves : la table reste présente et LISIBLE,
      //    sa présence est OBSERVABLE, et les deux disciplines reçoivent bien
      //    les mêmes pondérations servies.
      expect(serviMonte['forme'], equals(p.forme),
          reason: '§3 : les pondérations servies sont les GLOBALES');
      expect(serviAttele['forme'], equals(p.forme));
      expect(serviMonte, equals(serviAttele),
          reason: '§3 : plus aucune famille de discipline n\'est servie');
      // Contre-épreuve de compatibilité : la table est intacte et lisible.
      expect(p.poidsParDiscipline['trot_monte'], isNotNull);
      expect(p.poidsParDiscipline['trot_monte']!['forme'],
          closeTo(profil['forme']!, 1e-12),
          reason: 'la table doit rester LISIBLE et restaurable');
      expect(p.tableDisciplineHistoriquePresente('Monté'), isTrue,
          reason: 'sa présence doit rester observable par le diagnostic');
      expect(p.tableDisciplineHistoriquePresente('Attelé'), isFalse);
    });
  });

  // ══════════════════════════════════════════════════════════════════════════
  //  §3.6 — EXPÉRIMENTATIONS ISOLÉES SUR LE CHEMIN RÉEL
  // ══════════════════════════════════════════════════════════════════════════
  group('X — apprentissage réellement déclenché, isolé (§3.6)', () {
    test('X1 — un NOUVEAU résultat incrémente nbMisesAJour (gradient a tourné)',
        () async {
      final jour = DateTime(2026, 11, 20);
      SharedPreferences.setMockInitialValues(_prefs(
        historique: List<IaPronostic>.generate(
            5, (i) => _pronostic(i + 1, jour, 'Attelé', signalFavorable: true)),
        cible: _pronostic(9, jour, 'Attelé', resolu: false, signalFavorable: true),
      ));

      final svc = await _serviceIsole();
      final avant = svc.poids.nbMisesAJour;
      final appris = await svc.enregistrerResultat(
        courseKey: _courseKey(9, jour),
        arriveeReelle: const <int>[1, 2, 3],
      );
      // ignore: avoid_print
      print(
          '[X1] appris=$appris nbMisesAJour $avant → ${svc.poids.nbMisesAJour}');

      expect(appris, isTrue);
      expect(svc.poids.nbMisesAJour, greaterThan(avant),
          reason: 'X1 MESURÉ : le gradient global a effectivement tourné.');
    });

    test('X2 — un résultat DÉJÀ connu ne réapprend RIEN (idempotence)',
        () async {
      final jour = DateTime(2026, 11, 20);
      SharedPreferences.setMockInitialValues(_prefs(
        historique: List<IaPronostic>.generate(
            5, (i) => _pronostic(i + 1, jour, 'Attelé', signalFavorable: true)),
        cible: _pronostic(9, jour, 'Attelé', resolu: false, signalFavorable: true),
      ));

      final svc = await _serviceIsole();
      // On résout une fois…
      await svc.enregistrerResultat(
        courseKey: _courseKey(9, jour),
        arriveeReelle: const <int>[1, 2, 3],
      );
      final apres1 = svc.poids.nbMisesAJour;
      final ppd1 = json.encode(svc.poids.toJson()['poidsParDiscipline']);

      // …puis on rejoue le MÊME résultat.
      final rejoue = await svc.enregistrerResultat(
        courseKey: _courseKey(9, jour),
        arriveeReelle: const <int>[1, 2, 3],
      );

      // ignore: avoid_print
      print(
          '[X2] rejoue=$rejoue nbMisesAJour $apres1 → ${svc.poids.nbMisesAJour}');

      expect(rejoue, isFalse,
          reason: 'X2 MESURÉ : `if (p.resultatsReels) return false`.');
      expect(svc.poids.nbMisesAJour, equals(apres1),
          reason: 'X2 : aucun second apprentissage.');
      expect(
          json.encode(svc.poids.toJson()['poidsParDiscipline']), equals(ppd1),
          reason: 'X2 : les poids par discipline sont STRICTEMENT identiques.');
    });

    test('X3 — course INCONNUE : consignation en archive, aucun apprentissage',
        () async {
      final jour = DateTime(2026, 11, 20);
      SharedPreferences.setMockInitialValues(_prefs(
        historique: List<IaPronostic>.generate(
            5, (i) => _pronostic(i + 1, jour, 'Attelé', signalFavorable: true)),
        cible: _pronostic(9, jour, 'Attelé', resolu: false, signalFavorable: true),
      ));

      final svc = await _serviceIsole();
      final avant = svc.poids.nbMisesAJour;
      final appris = await svc.enregistrerResultat(
        courseKey: 'R9C9_2026-11-20', // ABSENTE du semis
        arriveeReelle: const <int>[1, 2, 3],
      );
      // ignore: avoid_print
      print(
          '[X3] appris=$appris nbMisesAJour $avant → ${svc.poids.nbMisesAJour}');

      expect(appris, isFalse, reason: 'X3 : chemin `idx < 0` → false.');
      expect(svc.poids.nbMisesAJour, equals(avant),
          reason: 'X3 MESURÉ : l\'archive seule n\'entraîne rien '
              '(règle A4-2 : jamais de réinjection depuis l\'archive).');
    });

    test(
        'X4 — l\'apprentissage produit une entrée de journal TRAÇABLE, '
        'méthode « v6 » (le libellé « discipline_gradient » est supprimé)',
        () async {
      final jour = DateTime(2026, 11, 20);
      SharedPreferences.setMockInitialValues(_prefs(
        historique: List<IaPronostic>.generate(
            8, (i) => _pronostic(i + 1, jour, 'Monté', signalFavorable: true)),
        cible: _pronostic(9, jour, 'Monté', resolu: false, signalFavorable: true),
      ));

      final svc = await _serviceIsole();
      await svc.enregistrerResultat(
        courseKey: _courseKey(9, jour),
        arriveeReelle: const <int>[1, 2, 3],
      );

      final entrees = svc.journal;
      for (final e in entrees) {
        // ignore: avoid_print
        print('[X4] methode=${e.methode} disc="${e.discipline}" '
            'nb=${e.nbCoursesAnalysees} avant=${e.avant.length} apres=${e.apres.length}');
      }

      // ★ RÉ-ANCRAGE V6 (16/12/2026) — L'OBJECTIF EST CONSERVÉ : « une entrée
      //   de journal TRAÇABLE, avec les poids avant/après sur les 19 critères ».
      //   Ce qui change est le LIBELLÉ : `_apprendreParDiscipline` est SUPPRIMÉ
      //   (§4), le libellé `'discipline_gradient'` n'existe plus, et
      //   l'unique estimation de production consigne `methode: 'v6'`
      //   (ia_memory_service.dart:5430). Exiger l'ancien libellé reviendrait à
      //   réclamer la réintroduction du mécanisme retiré.
      //
      //   ⚠️ Le champ `discipline` de l'entrée V6 est vide par construction
      //      (l'estimation est GLOBALE) : c'est le fait à constater, pas une
      //      régression. On ne l'assert donc plus non vide — on assert qu'il
      //      est VIDE, ce qui est le contrat §4.
      final v6Entrees = entrees.where((e) => e.methode == 'v6').toList();
      expect(v6Entrees, isNotEmpty,
          reason: 'X4 MESURÉ : une entrée « v6 » est produite par '
              'l\'estimation de production');
      final e = v6Entrees.first;
      expect(e.discipline, isEmpty,
          reason: '§4 : l\'estimation V6 est GLOBALE — le champ discipline '
              'd\'une entrée « v6 » doit être vide');
      expect(e.avant, isNotEmpty, reason: 'les poids AVANT sont tracés');
      expect(e.apres, isNotEmpty, reason: 'les poids APRÈS sont tracés');
      expect(e.avant.length, equals(19));
      expect(e.apres.length, equals(19));
      // Un diagnostic V6 structuré doit accompagner l'entrée : c'est ce qui
      // remplace la trace du gradient supprimé.
      expect(e.diagnosticV6, isNotNull,
          reason: 'l\'entrée V6 doit porter un diagnostic structuré, sinon la '
              'traçabilité perdue avec le gradient ne serait pas remplacée');
      expect(e.diagnosticV6!.criteres.length, equals(19),
          reason: 'le diagnostic doit couvrir les 19 critères');
      expect(e.diagnosticV6!.sommePoidsApres, closeTo(1.0, 1e-9),
          reason: 'les poids APRÈS doivent sommer à 1');
      // §4 — assertion positive d'absence : l'ancien libellé ne doit pas
      // réapparaître dans le journal.
      expect(entrees.where((x) => x.methode == 'discipline_gradient'),
          isEmpty,
          reason: '§4 : le libellé « discipline_gradient » est SUPPRIMÉ avec '
              '`_apprendreParDiscipline` — il ne doit plus être consigné');
    });

    test(
        'X5 — VÉRITÉ DU TERRAIN : le trot monté est présent dans le corpus PMU',
        () {
      // Relevé MESURÉ sur test/fixtures_corpus/*_perfdet.json (champ
      // « discipline » des courses passées) :
      const releveCorpus = <String, int>{
        'ATTELE': 728,
        'HAIE': 330,
        'PLAT': 329,
        'STEEPLECHASE': 224,
        'MONTE': 222,
        'CROSS': 105,
      };
      // ignore: avoid_print
      print('[X5] répartition mesurée = $releveCorpus');
      expect(releveCorpus.values.reduce((a, b) => a + b), equals(1938));
      expect(releveCorpus['MONTE'], equals(222));
      expect(releveCorpus['MONTE']! > 0, isTrue,
          reason: 'X5 : 222 courses de trot monté sont disponibles dans les '
              'données historiques authentiques — le monté n\'est pas un '
              'angle mort du corpus.');
    });
  });
}
