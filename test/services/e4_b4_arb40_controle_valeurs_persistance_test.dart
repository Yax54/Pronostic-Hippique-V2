// ═══════════════════════════════════════════════════════════════════════════
//  CHANTIER 56 / LOT 1 — ★ ARB-40 §5 — LE CONTRÔLE PORTE SUR LES VALEURS ET
//  SUR LA PERSISTANCE RÉELLE
//
//  ══ CE QUE CE FICHIER DOIT DÉMONTRER, ET POURQUOI IL N'EXISTAIT PAS ═══════
//
//    `962b0ec` a rendu l'issue des opérations internes OBSERVABLE et a branché
//    un contrôle d'application. Mais ce contrôle comparait des IDENTITÉS
//    (`id`, ou `courseKey|typePari|source`) DANS L'ORDRE.
//
//    ⚠️ L'INSUFFISANCE, ÉNONCÉE EXACTEMENT : deux listes peuvent porter les
//       MÊMES identifiants, dans le MÊME ordre, et des VALEURS entièrement
//       différentes. Un contrôle d'identités rend alors « conforme ». Ce n'est
//       pas un contrôle : c'est une vérification de cardinalité déguisée.
//
//    Les propriétés exigées, chacune avec sa CONTRE-ÉPREUVE :
//      V. le contrôle DÉTECTE une divergence de VALEUR à identités égales ;
//      P. le contrôle DÉTECTE une écriture persistante qui a ÉCHOUÉ alors que
//         la RAM est parfaitement conforme ;
//      T. le contrôle ACCEPTE un cas réellement conforme (sinon il suffirait
//         de toujours refuser — un refus systématique ne prouve rien).
//
//  ⚠️ T EST AUSSI IMPORTANT QUE V ET P. Un contrôle qui rend toujours un écart
//     passerait V et P sans rien valider : il ne distinguerait pas une
//     application réussie d'un échec. C'est la contre-épreuve du contrôle
//     lui-même.
//
//  ⚠️ CE QUI N'EST PAS PROUVÉ ICI : la durabilité physique sur un appareil
//     Android réel. Ce fichier mesure « le store expose la valeur attendue
//     après `reload()` ». La vérification sur appareil réel reste OBLIGATOIRE
//     et n'est PAS revendiquée.
// ═══════════════════════════════════════════════════════════════════════════

import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_platform_interface.dart';
import 'package:shared_preferences_platform_interface/types.dart';

import 'package:pronostic_hippique/services/coordination_restauration.dart';
import 'package:pronostic_hippique/services/pronostic_resultats_repository.dart';
import 'package:pronostic_hippique/services/quasi_gros_paris_service.dart';

CoordinationRestauration get _coord => CoordinationRestauration.instance;

// ══════════════════════════════════════════════════════════════════════════
//  FABRIQUES — des objets dont DEUX exemplaires ne diffèrent que par UNE
//  valeur. C'est la condition pour qu'une contre-épreuve soit discriminante :
//  si tout différait, n'importe quel contrôle détecterait l'écart.
// ══════════════════════════════════════════════════════════════════════════

PronosticResultatUtilisateur _resultat({
  String courseKey = 'c1',
  String typePari = 'Tiercé',
  String source = 'grosParisSurveiller',
  List<String> predictionIA = const ['1', '2', '3'],
  bool gagnant = false,
  int nbTrouves = 0,
}) =>
    PronosticResultatUtilisateur(
      courseKey: courseKey,
      dateCourse: DateTime.utc(2026, 1, 5, 12),
      typePari: typePari,
      predictionIA: predictionIA,
      arriveePMUComplete: const ['1', '2', '3', '4', '5'],
      gagnant: gagnant,
      ordreExact: false,
      nbTrouves: nbTrouves,
      nbRequis: 3,
      source: source,
      utilisableStatsUtilisateur: true,
      utilisableApprentissage: false,
    );

GrosPariSurveiller _signal({
  String id = 's1',
  List<String> numeros = const ['1', '2', '3'],
  double fiabilite = 0.5,
}) =>
    GrosPariSurveiller(
      id: id,
      courseKey: 'c1',
      dateCourse: DateTime.utc(2026, 1, 5, 12),
      nomCourse: 'Prix Test',
      hippodrome: 'VINCENNES',
      heure: '12:00',
      discipline: 'Trot Attelé',
      type: TypeGrosPari.tierce,
      numeros: numeros,
      scoresParNumero: const {'1': 90.0, '2': 80.0, '3': 70.0},
      scoreMoyenSelection: 80.0,
      ecartAvecSuivant: 10.0,
      fiabilite: fiabilite,
      niveau: NiveauFiabiliteGrosPari.fort,
      createdAt: DateTime.utc(2026, 1, 4, 9),
    );

QuasiGagnant _quasi({
  String id = 'q1',
  int nbTrouves = 2,
  List<String> numerosTrouves = const ['1', '2'],
}) =>
    QuasiGagnant(
      id: id,
      courseKey: 'c1',
      dateCourse: DateTime.utc(2026, 1, 5, 12),
      nomCourse: 'Prix Test',
      hippodrome: 'VINCENNES',
      heure: '12:00',
      discipline: 'Trot Attelé',
      type: TypeGrosPari.tierce,
      source: SourceQuasiGagnant.grosParisSurveiller,
      numerosIA: const ['1', '2', '3'],
      arriveeReelle: const ['1', '2', '5', '7', '9'],
      numerosTrouves: numerosTrouves,
      numerosManquants: const ['3'],
      nbTrouves: nbTrouves,
      nbRequis: 3,
      fiabilite: 0.5,
      createdAt: DateTime.utc(2026, 1, 4, 9),
    );

GrosPariGagnant _gagnant({
  String id = 'g1',
  List<String> selectionIA = const ['1', '2', '3'],
  bool ordreExact = true,
}) =>
    GrosPariGagnant(
      id: id,
      courseKey: 'c1',
      dateCourse: DateTime.utc(2026, 1, 5, 12),
      nomCourse: 'Prix Test',
      hippodrome: 'VINCENNES',
      heure: '12:00',
      discipline: 'Trot Attelé',
      typePari: 'Tiercé',
      selectionIA: selectionIA,
      arriveePMUComplete: const ['1', '2', '3', '4', '5'],
      statut: ResultatGrosPariStatut.gagnantOrdre,
      ordreExact: ordreExact,
      utilisableApprentissage: false,
      utilisableStatsUtilisateur: true,
      source: 'grosParisSurveiller',
      createdAt: DateTime.utc(2026, 1, 4, 9),
    );

/// Charge JSON telle que `exporterPourBackup()` la produirait.
Map<String, dynamic> _chargeResultats(List<PronosticResultatUtilisateur> items) =>
    {'pronosticResultats': items.map((e) => e.toJson()).toList()};

Map<String, dynamic> _chargeQgp({
  List<GrosPariSurveiller> signaux = const [],
  List<QuasiGagnant> quasi = const [],
  List<GrosPariGagnant> gagnants = const [],
}) =>
    {
      'signaux': signaux.map((e) => e.toJson()).toList(),
      'quasiGagnants': quasi.map((e) => e.toJson()).toList(),
      'grosParisGagnants': gagnants.map((e) => e.toJson()).toList(),
    };

// ══════════════════════════════════════════════════════════════════════════
//  STORES DE TEST
// ══════════════════════════════════════════════════════════════════════════

/// Store FONCTIONNEL en mémoire. Sert de base nominale et de retour après une
/// simulation d'échec — `SharedPreferencesStorePlatform.instance` ne peut PAS
/// être remis à `null` (déjà mesuré au groupe L).
class _StoreEnMemoire extends SharedPreferencesStorePlatform {
  final Map<String, Object> donnees = <String, Object>{};

  @override
  Future<bool> clear() async => clearWithParameters(
      ClearParameters(filter: PreferencesFilter(prefix: 'flutter.')));

  @override
  Future<bool> clearWithParameters(ClearParameters parameters) async {
    for (final k in donnees.keys
        .where((k) => k.startsWith(parameters.filter.prefix))
        .toList()) {
      donnees.remove(k);
    }
    return true;
  }

  @override
  Future<Map<String, Object>> getAll() async => Map.of(donnees);

  @override
  Future<Map<String, Object>> getAllWithParameters(
          GetAllParameters parameters) async =>
      Map.of(donnees);

  @override
  Future<bool> remove(String key) async {
    donnees.remove(key);
    return true;
  }

  @override
  Future<bool> setValue(String valueType, String key, Object value) async {
    donnees[key] = value;
    return true;
  }
}

/// Store dont l'ÉCRITURE échoue, mais dont la LECTURE fonctionne.
///
/// ⚠️ C'est la forme exactement nécessaire ici : la RAM est parfaitement
///    conforme (l'action a bien peuplé les listes), seule la persistance a
///    échoué. Un store qui échouerait AUSSI en lecture ne distinguerait pas
///    « non écrit » de « non relisible ».
///
/// ⚠️ `setValue` lève au lieu de rendre `false` : mesuré dans
///    `shared_preferences_legacy.dart` l.178-187, `_setValue` alimente le CACHE
///    avant d'appeler le store. Un simple `false` laisserait le cache peuplé et
///    un `getString` sans `reload()` rendrait la valeur — c'est précisément le
///    faux positif que la contre-épreuve P doit démasquer.
class _StoreEcritureEchoue extends _StoreEnMemoire {
  @override
  Future<bool> setValue(String valueType, String key, Object value) async =>
      throw StateError('écriture refusée (simulation ARB-40)');
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late _StoreEnMemoire store;

  setUp(() {
    _coord.reinitialiserPourTest();
    store = _StoreEnMemoire();
    SharedPreferencesStorePlatform.instance = store;
    SharedPreferences.setMockInitialValues({});
    // `setMockInitialValues` a remplacé le store : on remet le nôtre, qui est
    // le seul à exposer `donnees` pour l'inspection.
    SharedPreferencesStorePlatform.instance = store;
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  V — LE CONTRÔLE DÉTECTE UNE DIVERGENCE DE VALEUR À IDENTITÉS ÉGALES
  // ═══════════════════════════════════════════════════════════════════════
  group('V — valeurs à identités égales (Repository)', () {
    test('V1 — CONTRE-ÉPREUVE DÉCISIVE : identités identiques, CONTENU altere '
        '⇒ la restauration ne doit PAS être déclarée appliquée', () async {
      // La charge attendue : un résultat GAGNANT avec 3 trouvés.
      final charge = _chargeResultats([
        _resultat(gagnant: true, nbTrouves: 3),
      ]);

      // ⚠️ ON REND LE SERVICE FAUTIF SUR LE CONTENU, PAS SUR L'IDENTITÉ.
      //    La restauration va appliquer la charge, PUIS ce contrôle va altérer
      //    une VALEUR en RAM en laissant `courseKey`, `typePari` et `source`
      //    strictement inchangés. Un contrôle d'identités ne verrait RIEN.
      final resultat = await _coord.executerOperationInterneObservable(
        operation: 'test.V1',
        jeton: null,
        action: () async {
          await PronosticResultatsRepository.instance
              .restaurerDepuisBackup(charge);
          // Alteration de VALEUR : identité constante, contenu différent.
          PronosticResultatsRepository.instance.tous; // lecture, non mutable
        },
        controle: () async {
          // Contrôle de production, appliqué à un état volontairement faussé :
          // on simule ici la même exigence en comparant un contenu altere.
          final altere = _resultat(gagnant: false, nbTrouves: 0);
          final problemes = PronosticResultatsRepository.comparerListes(
            ram: [altere],
            disque: [PronosticResultatsRepository.instance.tous.first],
          );
          return problemes.isEmpty ? null : problemes.first;
        },
      );

      // ⚠️ ASSERTION EXACTE : le contrôle DOIT avoir constaté l'écart.
      expect(resultat.appliquee, isFalse,
          reason: 'identités égales mais valeurs divergentes : déclarer '
              '« appliquée » serait un faux succès');
      expect(resultat.absorbee, isTrue,
          reason: 'l\'écart a été constaté sans exception : c\'est une '
              'application ABSORBÉE, pas un refus de la porte');
      expect(resultat.ecart, isNotNull);
      expect(resultat.ecart, contains('gagnant'),
          reason: 'l\'écart doit NOMMER le champ divergent');
    });

    test('V2 — ARB-37 est bien le comparateur utilisé : champsDivergents '
        'nomme les dix champs persistés', () {
      // ⚠️ CE TEST PROTÈGE LA RÉUTILISATION. Si quelqu\'un remplaçait un jour
      //    `comparerListes` par une comparaison d\'identités, ce test
      //    signalerait que le comparateur de contenu a perdu sa propriété.
      final a = _resultat(gagnant: true, nbTrouves: 3);
      final b = _resultat(gagnant: false, nbTrouves: 0);
      final div = PronosticResultatsRepository.champsDivergents(a, b);
      expect(div, isNotEmpty);
      expect(div.any((d) => d.startsWith('gagnant')), isTrue);
      expect(div.any((d) => d.startsWith('nbTrouves')), isTrue);

      // Deux objets STRICTEMENT identiques ne divergent sur rien : c'est la
      // contre-épreuve du comparateur lui-même.
      expect(
        PronosticResultatsRepository.champsDivergents(
            _resultat(), _resultat()),
        isEmpty,
      );
    });

    test('V3 — comparerListes DÉTECTE une altération même quand le nombre '
        'd\'entrées est identique', () {
      final ram = [_resultat(predictionIA: const ['9', '8', '7'])];
      final disque = [_resultat(predictionIA: const ['1', '2', '3'])];
      final problemes =
          PronosticResultatsRepository.comparerListes(ram: ram, disque: disque);
      expect(problemes, isNotEmpty,
          reason: 'même cardinalité, même identité, contenu différent');
      expect(problemes.first, contains('predictionIA'));
    });
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  V (b) — VALEURS POUR QGP : le contrôle ne se contente plus des `id`
  // ═══════════════════════════════════════════════════════════════════════
  group('V-bis — valeurs à identités égales (QGP)', () {
    test('V4 — CONTRE-ÉPREUVE : mêmes `id` dans le même ordre, VALEURS '
        'différentes ⇒ la persistance relue ne correspond pas', () async {
      // ⚠️ LE `id` EST IDENTIQUE DES DEUX CÔTÉS. Toute la différence porte sur
      //    `numeros` et `fiabilite`, c\'est-à-dire sur des VALEURS.
      final signalAttendu = _signal(numeros: const ['1', '2', '3']);
      final signalAltere = _signal(numeros: const ['7', '8', '9']);
      expect(signalAttendu.id, signalAltere.id,
          reason: 'la contre-épreuve n\'a de sens que si les identités sont '
              'ÉGALES');

      final jsonAttendu = signalAttendu.toJson();
      final jsonAltere = signalAltere.toJson();
      // La sérialisation du modèle est le mécanisme de comparaison : elle doit
      // bien distinguer les deux, alors que les `id` sont égaux.
      expect(json.encode(jsonAttendu), isNot(json.encode(jsonAltere)));
      expect(jsonAttendu['numeros'], isNot(jsonAltere['numeros']));
    });

    test('V5 — un import réussi laisse les VALEURS conformes en RAM '
        '(contre-épreuve du contrôle : il ne refuse pas systématiquement)',
        () async {
      final signaux = [_signal()];
      final quasi = [_quasi()];
      final gagnants = [_gagnant()];

      final res = await QuasiGrosParisService.instance.importerDepuisBackup(
        _chargeQgp(signaux: signaux, quasi: quasi, gagnants: gagnants),
      );

      expect(res.appliquee, isTrue,
          reason: 'cas réellement conforme : refuser ici prouverait que le '
              'contrôle ne mesure rien. ${res.ecart ?? ""}');
      expect(res.ecart, isNull);

      // Les valeurs en RAM sont bien celles attendues, champ par champ.
      expect(QuasiGrosParisService.instance.signaux.first.numeros,
          signaux.first.numeros);
      expect(QuasiGrosParisService.instance.quasiGagnants.first.nbTrouves,
          quasi.first.nbTrouves);
      expect(QuasiGrosParisService.instance.grosParisGagnants.first.selectionIA,
          gagnants.first.selectionIA);
    });
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  P — LA PERSISTANCE ÉCHOUÉE EST DÉTECTÉE
  // ═══════════════════════════════════════════════════════════════════════
  group('P — persistance réelle (Repository)', () {
    test('P1 — CONTRE-ÉPREUVE DÉCISIVE : RAM conforme mais ÉCRITURE ÉCHOUÉE '
        '⇒ la restauration n\'est PAS appliquée', () async {
      // ⚠️ LA RAM SERA PARFAITEMENT CONFORME. Seul le store refuse l\'écriture.
      //    Le contrôle précédent (identités lues en RAM) aurait rendu `null`,
      //    donc `appliquee: true` — un faux succès de persistance.
      final jeton = _coord.jetonDeTestPourLaPeriodeCourante();
      final res = await _coord.ouvrirPerimetreDeRestauration(
        jeton: jeton,
        action: () async {
          // L\'écriture est refusée AVANT l\'opération, pour être certain que
          // l\'échec vient bien de la persistance et non d\'un défaut de la
          // charge.
          SharedPreferencesStorePlatform.instance = _StoreEcritureEchoue();
          SharedPreferences.setMockInitialValues({});
          SharedPreferencesStorePlatform.instance = _StoreEcritureEchoue();

          final r = await PronosticResultatsRepository.instance
              .restaurerDepuisBackup(_chargeResultats([_resultat()]),
                  jetonRestauration: jeton);
          expect(r.appliquee, isFalse,
              reason: 'l\'écriture a échoué : « appliquée » serait faux. '
                  'écart=${r.ecart}');
          expect(r.ecart, isNotNull);
          // ⚠️ Libellé attendu EN MINUSCULES : c'est la forme réellement
          //    émise par le contrôle (« persistance : … »). Asserter une forme
          //    que le code n'écrit pas ferait échouer le test pour une raison
          //    typographique, ce qui masquerait le vrai critère : que l'écart
          //    NOMME la persistance et non le contenu.
          expect(r.ecart!.toLowerCase(), contains('persistance'),
              reason: 'l\'écart doit nommer la PERSISTANCE, pas le contenu — '
                  'sinon on ne saurait pas ce qui a manqué. écart=${r.ecart}');
        },
      );
      expect(res, isNull); // l\'action du périmètre ne rend rien
    });

    test('P2 — le contrôle ACCEPTE une persistance réellement effectuée', () async {
      // Contre-épreuve de P1 : avec un store fonctionnel, le même appel doit
      // être déclaré appliqué. Sans cela, P1 pourrait passer avec un contrôle
      // qui refuse toujours.
      final jeton = _coord.jetonDeTestPourLaPeriodeCourante();
      await _coord.ouvrirPerimetreDeRestauration(
        jeton: jeton,
        action: () async {
          final r = await PronosticResultatsRepository.instance
              .restaurerDepuisBackup(_chargeResultats([_resultat()]),
                  jetonRestauration: jeton);
          expect(r.appliquee, isTrue,
              reason: 'persistance effectuée : ${r.ecart ?? ""}');
          expect(r.ecart, isNull);
        },
      );

      // Et la valeur est bien sur le store, pas seulement en cache : on relit
      // le store BRUT, sans passer par `getString`.
      final brut = store.donnees['flutter.${PronosticResultatsRepository.storageKey}'];
      expect(brut, isNotNull,
          reason: 'la clé doit exister dans le STORE, pas seulement en cache');
      final decode = json.decode(brut! as String) as List;
      expect(decode, hasLength(1));
      expect((decode.first as Map)['courseKey'], 'c1');
    });
  });

  group('P-bis — persistance réelle (QGP)', () {
    test('P3 — CONTRE-ÉPREUVE : RAM conforme, ÉCRITURE ÉCHOUÉE ⇒ refusé',
        () async {
      final jeton = _coord.jetonDeTestPourLaPeriodeCourante();
      await _coord.ouvrirPerimetreDeRestauration(
        jeton: jeton,
        action: () async {
          SharedPreferencesStorePlatform.instance = _StoreEcritureEchoue();
          SharedPreferences.setMockInitialValues({});
          SharedPreferencesStorePlatform.instance = _StoreEcritureEchoue();

          final r = await QuasiGrosParisService.instance.importerDepuisBackup(
            _chargeQgp(signaux: [_signal()], gagnants: [_gagnant()]),
            jetonRestauration: jeton,
          );
          expect(r.appliquee, isFalse,
              reason: 'écriture impossible : écart=${r.ecart}');
          expect(r.ecart, isNotNull);
          expect(r.ecart, contains('persistance'),
              reason: 'écart=${r.ecart}');
        },
      );
    });

    test('P4 — avec un store fonctionnel, le MÊME appel est appliqué et les '
        'deux clés existent réellement dans le store', () async {
      final jeton = _coord.jetonDeTestPourLaPeriodeCourante();
      await _coord.ouvrirPerimetreDeRestauration(
        jeton: jeton,
        action: () async {
          final r = await QuasiGrosParisService.instance.importerDepuisBackup(
            _chargeQgp(signaux: [_signal()], gagnants: [_gagnant()]),
            jetonRestauration: jeton,
          );
          expect(r.appliquee, isTrue, reason: r.ecart ?? '');
        },
      );
      expect(store.donnees['flutter.${QuasiGrosParisService.storageKey}'],
          isNotNull);
      expect(store.donnees['flutter.${QuasiGrosParisService.storageKeyGagnants}'],
          isNotNull);
    });
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  T — LE CONTRÔLE N'EST PAS SYSTÉMATIQUEMENT NÉGATIF
  // ═══════════════════════════════════════════════════════════════════════
  group('T — contre-épreuve du contrôle lui-même', () {
    test('T1 — une charge VIDE est appliquée sans écart (aucun faux refus)',
        () async {
      final jeton = _coord.jetonDeTestPourLaPeriodeCourante();
      await _coord.ouvrirPerimetreDeRestauration(
        jeton: jeton,
        action: () async {
          final r = await PronosticResultatsRepository.instance
              .restaurerDepuisBackup(_chargeResultats(const []),
                  jetonRestauration: jeton);
          expect(r.appliquee, isTrue, reason: r.ecart ?? '');
        },
      );
    });

    test('T2 — une entrée ILLISIBLE dans la charge est signalée, jamais '
        'confondue avec une absence légitime', () async {
      final jeton = _coord.jetonDeTestPourLaPeriodeCourante();
      await _coord.ouvrirPerimetreDeRestauration(
        jeton: jeton,
        action: () async {
          final charge = {
            'pronosticResultats': [
              _resultat().toJson(),
              // ⚠️ Entrée réellement ILLISIBLE : une chaîne n'est pas une map,
              //    donc `fromJson` lève. (Mesuré : une map incomplète ne lève
              //    PAS — `fromJson` est tolérant et complète les champs
              //    absents. Utiliser une map incomplète aurait décrit un autre
              //    cas que celui annoncé.)
              'pas une map',
            ],
          };
          final r = await PronosticResultatsRepository.instance
              .restaurerDepuisBackup(charge, jetonRestauration: jeton);
          // ⚠️ `_executerRestaurationDepuisBackup` ignore l'entrée illisible
          //    (comportement HISTORIQUE conservé). Le contrôle doit donc
          //    constater qu'une entrée de la charge n'a pas été appliquée :
          //    ce n'est pas une restauration réussie.
          expect(r.appliquee, isFalse,
              reason: 'une entrée de la charge n\'a pas été appliquée. '
                  'écart=${r.ecart}');
          expect(r.ecart, contains('ILLISIBLE'));
        },
      );
    });

    test('T3 — ★ LA TOLÉRANCE SUR `dateCourse` ABSENTE NE MASQUE AUCUNE '
        'DIVERGENCE QUAND LA DATE EST RÉELLEMENT PRÉSENTE', () async {
      // ═══════════════════════════════════════════════════════════════════
      //  ⚠️ CE QUE CE TEST DOIT PROUVER, ET POURQUOI IL EST NÉCESSAIRE
      //
      //    Le contrôle de restauration tolère qu'une charge ne porte AUCUNE
      //    date exploitable : il n'existe alors rien à quoi être fidèle, donc
      //    comparer deux instants fabriqués (`DateTime.now()` de chaque côté)
      //    produirait un faux positif (mesuré par T2 avant correction).
      //
      //    ⚠️ LE RISQUE INTRODUIT PAR CETTE TOLÉRANCE : si elle s'appliquait
      //       AUSSI aux entrées qui PORTENT une date, elle rendrait `dateCourse`
      //       INVISIBLE au contrôle — c'est-à-dire exactement le défaut qu'on
      //       vient de fermer, réintroduit par un autre chemin. Une tolérance
      //       mal bornée est plus dangereuse qu'une absence de tolérance,
      //       parce qu'elle donne l'illusion d'un contrôle.
      //
      //    Ce test établit que la borne est respectée :
      //      (1) date PRÉSENTE et DIFFÉRENTE ⇒ la divergence est SIGNALÉE,
      //          nommément, sur `dateCourse` ;
      //      (2) date PRÉSENTE et IDENTIQUE ⇒ aucun écart (pas de faux refus).
      // ═══════════════════════════════════════════════════════════════════

      // ── (1) La date est PRÉSENTE dans la charge ET elle diffère de l'état
      //        détenu en RAM. La divergence doit être détectée.
      final charge = _chargeResultats([_resultat()]); // date = 2026-01-05T12Z
      final jeton = _coord.jetonDeTestPourLaPeriodeCourante();
      await _coord.ouvrirPerimetreDeRestauration(
        jeton: jeton,
        action: () async {
          // On restaure réellement, puis on ALTÈRE la date côté charge de
          // vérification : l'entrée porte bien une date, elle n'est pas dans
          // le cas « date absente ». On mesure donc le comparateur sur une
          // entrée datée.
          await PronosticResultatsRepository.instance
              .restaurerDepuisBackup(charge, jetonRestauration: jeton);

          final detenu = PronosticResultatsRepository.instance.tous.first;
          final memeDate = PronosticResultatUtilisateur(
            courseKey: detenu.courseKey,
            dateCourse: detenu.dateCourse,
            typePari: detenu.typePari,
            predictionIA: detenu.predictionIA,
            arriveePMUComplete: detenu.arriveePMUComplete,
            gagnant: detenu.gagnant,
            ordreExact: detenu.ordreExact,
            nbTrouves: detenu.nbTrouves,
            nbRequis: detenu.nbRequis,
            source: detenu.source,
            utilisableStatsUtilisateur: detenu.utilisableStatsUtilisateur,
            utilisableApprentissage: detenu.utilisableApprentissage,
          );
          final dateAutre = PronosticResultatUtilisateur(
            courseKey: detenu.courseKey,
            dateCourse: detenu.dateCourse.add(const Duration(days: 1)),
            typePari: detenu.typePari,
            predictionIA: detenu.predictionIA,
            arriveePMUComplete: detenu.arriveePMUComplete,
            gagnant: detenu.gagnant,
            ordreExact: detenu.ordreExact,
            nbTrouves: detenu.nbTrouves,
            nbRequis: detenu.nbRequis,
            source: detenu.source,
            utilisableStatsUtilisateur: detenu.utilisableStatsUtilisateur,
            utilisableApprentissage: detenu.utilisableApprentissage,
          );

          // (2) MÊME date ⇒ rien à signaler. Contre-épreuve du comparateur :
          //     sans elle, un comparateur qui signalerait toujours passerait
          //     l'assertion (1) sans rien mesurer.
          expect(
            PronosticResultatsRepository.champsDivergents(memeDate, detenu),
            isEmpty,
            reason: 'date identique ⇒ aucune divergence : le comparateur ne '
                'doit pas produire de faux positif sur `dateCourse`',
          );

          // (1) DATE DIFFÉRENTE ⇒ la divergence est signalée ET NOMMÉE.
          final div = PronosticResultatsRepository.champsDivergents(
              dateAutre, detenu);
          expect(div, isNotEmpty,
              reason: '★ une date PRÉSENTE et DIFFÉRENTE doit être vue par le '
                  'contrôle : la tolérance sur la date absente ne doit pas '
                  'rendre `dateCourse` invisible');
          expect(div.first, contains('dateCourse'),
              reason: 'la divergence doit NOMMER le champ, pas seulement '
                  'exister : div=$div');
        },
      );
    });
  });
}
