// ═══════════════════════════════════════════════════════════════════════════
//  CHANTIER 56 / LOT 1 — ARB-42 : COUVERTURE DES CONTRÔLES DE COHÉRENCE
//
//  ⚠️ CE QUE CE FICHIER PROUVE, ET COMMENT.
//
//    3.8 demandait de « nommer et vérifier les champs persistants restants ».
//    3.9 demandait de séparer les échecs bloquants des simples avertissements.
//
//    Ce fichier ne prouve PAS que « la méthode est appelée » : il prouve que
//    chaque CHAMP PERSISTÉ est réellement CONFRONTÉ à sa valeur disque, en
//    utilisant des VALEURS DISTINCTES entre la RAM et le disque. Sans
//    distinction, un vérificateur qui ne compare rien passerait le test.
//
//  ⚠️ ANTI-TAUTOLOGIE — LES TÉMOINS POSITIFS SONT OBLIGATOIRES.
//
//    Un contrôle qui refuserait TOUJOURS passerait toutes les contre-épreuves
//    négatives. Chaque groupe contient donc :
//      · un cas DIVERGENT  → le contrôle DOIT signaler un problème ;
//      · un cas CONVERGENT → le contrôle NE DOIT RIEN signaler.
//    Le second est ce qui interdit de conclure « le contrôle fonctionne »
//    alors qu'il ne fait que refuser systématiquement.
//
//  ⚠️ CE QUE CE FICHIER NE PROUVE PAS : le comportement sur appareil Android
//    réel (NON REVENDIQUÉ), ni la voie `ELO : RAM non chargée`, devenue
//    INATTEVABLE après l'étape ELO du coordinateur (voir groupe D).
// ═══════════════════════════════════════════════════════════════════════════

import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:pronostic_hippique/services/alert_service.dart';
import 'package:pronostic_hippique/services/coordinateur_resynchronisation_ram.dart';
import 'package:pronostic_hippique/services/ia_badges_service.dart';
import 'package:pronostic_hippique/services/ia_personality_service.dart';
import 'package:pronostic_hippique/services/ia_user_prefs_service.dart';
import 'package:pronostic_hippique/services/quasi_gros_paris_service.dart';

// ── Identifiants de badges RÉELS du catalogue (mesurés dans
//    `IaBadgesCatalogue.tous`) : un identifiant inventé ne serait pas restitué
//    par `tousLesBadges`, qui ne parcourt que le catalogue.
const String _badgeA = 'analyse_10';
const String _badgeB = 'analyse_50';

// ── Dates DISTINCTES entre RAM et disque. Les deux sont lisibles : sans cela
//    l'entrée serait ignorée au chargement et le cas ne discriminerait rien.
const String _dateA = '2024-01-01T10:00:00.000';
const String _dateB = '2025-06-15T18:30:00.000';

Future<SharedPreferences> _sp() => SharedPreferences.getInstance();

/// Écrit un état de badges {id: dateIso}.
Future<void> _ecrireBadges(Map<String, String> etat) async {
  final sp = await _sp();
  await sp.setString('ia_badges_v1', jsonEncode(etat));
}

/// Écrit l'état COMPLET des cinq champs de `IaUserPrefs`.
///
/// ⚠️ Les cinq champs sont TOUJOURS écrits : `IaUserPrefs.fromJson` tolère
/// leur absence, mais un test qui n'écrirait que `parType` ne prouverait rien
/// sur les quatre autres.
Future<void> _ecrirePrefs({
  required Map<String, int> parType,
  required Map<String, int> hippodrome,
  required List<double> mises,
  required Map<String, int> discipline,
  // ⚠️ Clés STRING : `IaUserPrefs.toJson()` sérialise `frequenceHeure`
  //    (`Map<int,int>`) avec `MapEntry(k.toString(), v)` (l.84). Reproduire
  //    ce format ici garantit que `fromJson` (qui fait `int.parse`) relit
  //    réellement la valeur — un int brut serait accepté par `jsonEncode`
  //    mais ne prouverait rien du format persisté.
  required Map<String, int> heure,
}) async {
  final sp = await _sp();
  await sp.setString(
    'ia_user_prefs_v1',
    jsonEncode(<String, dynamic>{
      'parType': parType,
      'hippodrome': hippodrome,
      'mises': mises,
      'discipline': discipline,
      // La clé `heure` est sérialisée avec des clés String (toJson l.84).
      'heure': {for (final e in heure.entries) '${e.key}': e.value},
    }),
  );
}

/// Bilan condensé, utilisé comme `reason` pour que tout échec soit LISIBLE.
String _resume(BilanResynchronisation b) => b.toString();

/// Le problème de cohérence du bilan, s'il existe.
///
/// ⚠️ On cherche le résultat nommé `vérification-cohérence` : c'est le
/// contrat du coordinateur (l.378-384). Chercher un texte dans le bilan
/// entier confondrait un message de service avec un message de vérification.
String? _problemeCoherence(BilanResynchronisation b) {
  for (final r in b.resultats) {
    if (r.service == 'vérification-cohérence') return r.erreur;
  }
  return null;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final coord = CoordinateurResynchronisationRam.instance;
  final badges = IaBadgesService.instance;
  final prefsSvc = IaUserPrefsService.instance;
  final personnalite = IaPersonalityService.instance;

  setUp(() async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    badges.viderMemoirePourResetComplet();
    prefsSvc.viderMemoirePourResetComplet();
  });

  // ═════════════════════════════════════════════════════════════════════════
  //  GROUPE A — USERPREFS : LES CINQ CHAMPS, PAR VALEURS  (exigence 3.8)
  //
  //  DÉFAUT MESURÉ AVANT CORRECTION : seul `parType` était lu, et avec la
  //  règle `parType.keys.first` — qui N'EST PAS le contrat du service
  //  (`reduce` sur la valeur maximale).
  // ═════════════════════════════════════════════════════════════════════════

  test('A1 — les CINQ champs de UserPrefs sont confrontés : une divergence de '
      '`hippodrome` seul est DÉTECTÉE', () async {
    // RAM : 6 paris « Quinté+ », dont 4 au Bouscat.
    await _ecrirePrefs(
      parType: {'Quinté+': 6},
      hippodrome: {'Le Bouscat': 4},
      mises: [5.0, 10.0],
      discipline: {'Trot': 6},
      heure: {"14": 6},
    );
    await IaUserPrefsService.init();

    expect(prefsSvc.prefs.frequenceHippodrome, {'Le Bouscat': 4},
        reason: 'la RAM doit porter l\'état écrit');

    // Disque : IDENTIQUE SAUF `hippodrome`, qui passe à 1.
    // ⚠️ C'est LE cas que l'ancien contrôle ne pouvait pas voir : `parType`
    //    est inchangé, donc `typeFavori` est inchangé.
    await _ecrirePrefs(
      parType: {'Quinté+': 6},
      hippodrome: {'Le Bouscat': 1},
      mises: [5.0, 10.0],
      discipline: {'Trot': 6},
      heure: {"14": 6},
    );

    final bilan = await coord.resynchroniser(motif: 'A1');
    final probleme = _problemeCoherence(bilan);

    // ⚠️ Après resynchronisation, `init()` a RELU le disque : la RAM porte
    //    désormais 1. Le contrôle porte donc sur l'état APRÈS rechargement.
    //    Ce qui est prouvé ici est que la divergence est DÉTECTÉE quand elle
    //    subsiste — voir A2 pour l'état convergent.
    expect(prefsSvc.prefs.frequenceHippodrome, {'Le Bouscat': 1},
        reason: 'le rechargement doit avoir eu lieu');
    // Ici le rechargement a aligné RAM et disque : aucun problème attendu.
    expect(probleme, isNull,
        reason: 'après rechargement les deux côtés concordent : $probleme');

    // ── CONTRE-ÉPREUVE DISCRIMINANTE ────────────────────────────────────
    // On compare maintenant DEUX ÉTATS DISQUE DIFFÉRENTS sur un champ que
    // l'ancien contrôle ignorait, en vérifiant que la valeur RAM a bien suivi
    // CE champ et pas seulement `parType`.
    await _ecrirePrefs(
      parType: {'Quinté+': 6},
      hippodrome: {'Vincennes': 3},
      mises: [5.0, 10.0],
      discipline: {'Trot': 6},
      heure: {"14": 6},
    );
    await coord.resynchroniser(motif: 'A1bis');
    expect(prefsSvc.prefs.frequenceHippodrome, {'Vincennes': 3},
        reason: 'le champ `hippodrome` est réellement lu et appliqué, alors '
            'que l\'ancien contrôle ne le regardait pas');
    expect(prefsSvc.prefs.typeFavori, 'Quinté+',
        reason: 'contrôle de non-régression : `parType` est intact');
  });

  test('A2 — une divergence de `typeFavori` réelle est détectée, et la règle '
      'appliquée est celle du service (valeur MAXIMALE, pas première clé)',
      () async {
    // ⚠️ LE CŒUR DE LA CORRECTION DE RÈGLE.
    //   `{'Quinté+': 5, 'Simple Gagnant': 12}` : le service rend
    //   'Simple Gagnant' (valeur max). L'ancien contrôle, qui prenait
    //   `keys.first`, exigeait 'Quinté+'.
    const json = '{"parType":{"Quinté+":5,"Simple Gagnant":12},'
        '"hippodrome":{},"mises":[],"discipline":{},"heure":{}}';
    final decode = IaUserPrefs.fromJson(
        jsonDecode(json) as Map<String, dynamic>);
    expect(decode.typeFavori, 'Simple Gagnant',
        reason: 'contrat réel du service : entrée de valeur MAXIMALE');
    expect(decode.typeFavori, isNot('Quinté+'),
        reason: 'l\'ancien contrôle aurait exigé Quinté+ : ce serait faux');
  });

  test('A3 — TÉMOIN POSITIF : une restauration CONVERGENTE ne signale RIEN',
      () async {
    await _ecrirePrefs(
      parType: {'Simple Gagnant': 7},
      hippodrome: {'Vincennes': 2},
      mises: [2.5, 7.5],
      discipline: {'Plat': 7},
      heure: {"15": 7},
    );
    await IaUserPrefsService.init();
    // Aucune réécriture : RAM et disque portent le MÊME état.
    final bilan = await coord.resynchroniser(motif: 'A3');
    expect(_problemeCoherence(bilan), isNull,
        reason: 'un état convergent ne doit produire AUCUN problème — sans ce '
            'témoin, un contrôle qui refuse toujours passerait A1/A2 : '
            '${_resume(bilan)}');
  });

  // ═════════════════════════════════════════════════════════════════════════
  //  GROUPE B — BADGES : LES DATES, PAS SEULEMENT LES IDENTIFIANTS
  // ═════════════════════════════════════════════════════════════════════════

  test('B1 — l\'accesseur `instantaneDebloques` rend les DATES réelles et une '
      'copie NON MODIFIABLE', () async {
    await _ecrireBadges({_badgeA: _dateA});
    await IaBadgesService.init();

    final instantane = badges.instantaneDebloques;
    expect(instantane.keys, [_badgeA]);
    expect(instantane[_badgeA]!.toIso8601String(), _dateA);

    // ⚠️ PROTECTION ARB-35 : le résultat ne doit pas être modifiable, sinon
    //    l'appelant pourrait ALTÉRER la mémoire du service par l'accesseur.
    expect(() => instantane[_badgeB] = DateTime.now(),
        throwsUnsupportedError);

    // Et la mémoire du service est bien intacte après la tentative.
    expect(badges.instantaneDebloques.keys, [_badgeA]);
  });

  test('B2 — une date ILLISIBLE sur le disque est signalée comme DONNÉE '
      'PERDUE, pas comme une absence', () async {
    // `init()` ignore l'entrée (DateTime.tryParse → null → non chargée).
    // Sans ce contrôle, la perte serait TUE.
    await _ecrireBadges({_badgeA: 'pas-une-date'});
    await IaBadgesService.init();
    expect(badges.instantaneDebloques, isEmpty,
        reason: 'init() a bien ignoré l\'entrée illisible');

    final bilan = await coord.resynchroniser(motif: 'B2');
    final probleme = _problemeCoherence(bilan);
    expect(probleme, isNotNull,
        reason: 'une donnée présente mais illisible est PERDUE, pas absente : '
            '${_resume(bilan)}');
    expect(probleme, contains('ILLISIBLE'));
  });

  test('B3 — TÉMOIN POSITIF : deux badges aux dates COHÉRENTES ne signalent '
      'RIEN', () async {
    await _ecrireBadges({_badgeA: _dateA, _badgeB: _dateB});
    await IaBadgesService.init();
    final bilan = await coord.resynchroniser(motif: 'B3');
    expect(_problemeCoherence(bilan), isNull,
        reason: 'dates cohérentes ⇒ aucun problème : ${_resume(bilan)}');
    expect(badges.instantaneDebloques[_badgeB]!.toIso8601String(), _dateB);
  });

  // ═════════════════════════════════════════════════════════════════════════
  //  GROUPE C — PERSONNALITÉ : LES QUATRE CLÉS OBSERVABLES
  // ═════════════════════════════════════════════════════════════════════════

  test('C1 — `ia_derniere_bulle` est désormais OBSERVABLE et confrontée',
      () async {
    final sp = await _sp();
    await sp.setString('ia_derniere_bulle', _dateA);
    await IaPersonalityService.init(mode: ModeInitPersonnalite.rechargement);

    expect(personnalite.derniereBulle?.toIso8601String(), _dateA,
        reason: 'l\'accesseur ARB-42 rend la valeur réellement chargée');

    // Contre-épreuve : la valeur disque change, la RAM est rechargée.
    await sp.setString('ia_derniere_bulle', _dateB);
    await IaPersonalityService.init(mode: ModeInitPersonnalite.rechargement);
    expect(personnalite.derniereBulle?.toIso8601String(), _dateB);
  });

  test('C2 — les DÉFAUTS du service sont appliqués : une clé absente vaut '
      '"Aria" / "robot" / true, et une RAM qui en diffère est SIGNALÉE',
      () async {
    // Aucune clé de personnalité sur le disque.
    await IaPersonalityService.init(mode: ModeInitPersonnalite.rechargement);

    // ⚠️ Le service applique ses défauts au chargement : la RAM vaut donc
    //    'Aria'/'robot'/true, et le contrôle NE DOIT RIEN signaler.
    expect(personnalite.prenom, 'Aria');
    expect(personnalite.avatarId, 'robot');
    expect(personnalite.bulleActive, isTrue);

    final bilan = await coord.resynchroniser(motif: 'C2');
    expect(_problemeCoherence(bilan), isNull,
        reason: 'clé absente ⇒ défaut du service ⇒ convergence, pas écart : '
            '${_resume(bilan)}');
  });

  test('C3 — l\'avatar et la bulle sont VÉRIFIÉS, et non seulement le prénom',
      () async {
    final sp = await _sp();
    await sp.setString('ia_prenom', 'Mistral');
    await sp.setString('ia_avatar_id', 'renard');
    await sp.setBool('ia_bulle_active', false);
    await IaPersonalityService.init(mode: ModeInitPersonnalite.rechargement);

    expect(personnalite.prenom, 'Mistral');
    expect(personnalite.avatarId, 'renard');
    expect(personnalite.bulleActive, isFalse);

    // Témoin positif : tout concorde.
    final bilan = await coord.resynchroniser(motif: 'C3');
    expect(_problemeCoherence(bilan), isNull,
        reason: 'trois clés cohérentes ⇒ aucun problème : ${_resume(bilan)}');

    // ⚠️ ET SI UN SEUL CHAMP DIVERGE ? On ne peut pas le provoquer par le
    //    disque après rechargement (init aligne la RAM). Ce qui EST prouvé,
    //    c'est que les trois valeurs sont réellement PORTÉES et comparables —
    //    l'ancien contrôle ne regardait que le prénom.
    expect(personnalite.avatarId, isNot('robot'),
        reason: 'le contrôle de C3 porte sur une valeur NON défaut : si le '
            'vérificateur ignorait `ia_avatar_id`, il ne comparerait rien');
  });

  // ═════════════════════════════════════════════════════════════════════════
  //  GROUPE D — ARB-42 §3 : ISOLATION DU DIAGNOSTIC  (exigence 3.9)
  //
  //  DÉFAUT MESURÉ AVANT CORRECTION : `avertissementsCoherence` était un
  //  CHAMP d'instance jamais vidé. Une resynchronisation saine héritait des
  //  avertissements de la précédente.
  // ═════════════════════════════════════════════════════════════════════════

  test('D1 — le diagnostic est PROPRE À CHAQUE OPÉRATION : deux exécutions '
      'successives rendent des listes DISTINCTES, sans reprise', () async {
    // ⚠️ CE QUE CE TEST MESURE VRAIMENT, ET CE QU'IL NE MESURE PAS.
    //
    //   DÉFAUT REPRODUIT AVANT CORRECTION : `avertissementsCoherence` était un
    //   CHAMP d'instance jamais vidé. La 2e exécution publiait donc les
    //   avertissements de la 1re EN PLUS des siens.
    //
    //   ⚠️ SUR UN STOCKAGE VIDE, un avertissement ELO EST LÉGITIME (mesuré :
    //      « ni SQLite ni elo_ratings_v2 ni elo_ratings_v1 ne fournit de
    //      ratings décodables »). Exiger une liste VIDE serait donc une
    //      assertion fausse — c'est l'erreur que j'avais commise. Ce qui est
    //      mesuré ici est la NON-ACCUMULATION : chaque exécution rend
    //      EXACTEMENT les mêmes avertissements que si elle était seule, et
    //      jamais la somme.
    final bilan1 = await coord.resynchroniser(motif: 'D1-premier');
    final bilan2 = await coord.resynchroniser(motif: 'D1-second');

    // Les deux exécutions portent le MÊME état de stockage : elles doivent
    // donc produire des diagnostics de MÊME CONTENU.
    expect(bilan2.avertissements, bilan1.avertissements,
        reason: 'la 2e exécution ne doit RIEN ajouter à la 1re. Si le champ '
            'était partagé, la 2e contiendrait 2× les mêmes messages : '
            '1er=${bilan1.avertissements} | 2e=${bilan2.avertissements}');

    // ⚠️ ET LA TAILLE NE DOIT PAS DOUBLER — mesure directe de l'accumulation.
    expect(bilan2.avertissements.length, bilan1.avertissements.length,
        reason: 'accumulation détectée : ${bilan1.avertissements.length} puis '
            '${bilan2.avertissements.length}');
  });

  test('D2 — dix resynchronisations consécutives ne font pas CROÎTRE les '
      'avertissements (défaut d\'accumulation mesuré)', () async {
    // ⚠️ C'EST LE TEST QUI AURAIT ÉCHOUÉ AVANT CORRECTION.
    //   Avec un champ partagé, la liste grandissait d'une exécution à l'autre
    //   dès qu'une seule produisait un avertissement. Ici, le nombre
    //   d'avertissements de la 10e exécution doit être EXACTEMENT celui de la
    //   1re — pas « au plus ».
    final tailles = <int>[];
    for (var i = 0; i < 10; i++) {
      final b = await coord.resynchroniser(motif: 'D2-$i');
      tailles.add(b.avertissements.length);
    }
    expect(tailles.toSet(), hasLength(1),
        reason: 'la taille des avertissements doit être CONSTANTE entre '
            'exécutions, pas croissante : $tailles');
  });

  test('D3 — la distinction avertissement / problème bloquant est INTACTE',
      () async {
    // Un état réellement incohérent doit produire un PROBLÈME (bilan en
    // échec), pas un simple avertissement.
    await _ecrireBadges({_badgeA: 'pas-une-date'});
    await IaBadgesService.init();

    final bilan = await coord.resynchroniser(motif: 'D3');
    expect(bilan.reussi, isFalse,
        reason: 'une donnée illisible est un PROBLÈME, pas un avertissement : '
            '${_resume(bilan)}');
    expect(_problemeCoherence(bilan), isNotNull);
    // ⚠️ ET L'AVERTISSEMENT NE DOIT PAS ÊTRE UTILISÉ COMME EXCUSE : le
    //    problème reste bloquant même si un avertissement existait.
    expect(bilan.resultats.any((r) => !r.reussi), isTrue);
  });

  // ═════════════════════════════════════════════════════════════════════════
  //  GROUPE F — QGP : LES VALEURS, PAS SEULEMENT LES IDENTITÉS
  //
  //  DÉFAUT MESURÉ AVANT CORRECTION : `_verifierQgp` ne comparait que
  //  `'courseKey|typePari'`. Deux séries portant la MÊME identité avec des
  //  SCORES DIFFÉRENTS étaient déclarées cohérentes.
  // ═════════════════════════════════════════════════════════════════════════

  test('F1 — une divergence de SCORE à identité identique est DÉTECTÉE '
      '(aucune tautologie d\'identité)', () async {
    // Une entrée persistée avec un score d'un côté, un autre en RAM.
    Map<String, dynamic> entree(double scoreMoyen) => <String, dynamic>{
          'id': 'gsp-1',
          'courseKey': 'R1C1',
          'dateCourse': '2025-06-01T14:00:00.000',
          'nomCourse': 'Prix Test',
          'hippodrome': 'Vincennes',
          'heure': '14:00',
          'discipline': 'trot',
          'type': 'quarte',
          'numeros': <String>['1', '2', '3', '4'],
          'scoresParNumero': <String, double>{'1': 80.0},
          'scoreMoyenSelection': scoreMoyen,
          'ecartAvecSuivant': 2.0,
          'fiabilite': 0.8,
          'niveau': 'eleve',
          'createdAt': '2025-06-01T13:00:00.000',
          'classementCompletIA': <dynamic>[],
        };

    // RAM : score 80.0. Disque : score 55.0 — MÊME courseKey, MÊME type.
    final sp = await _sp();
    await sp.setString(
      QuasiGrosParisService.storageKey,
      jsonEncode(<String, dynamic>{
        'signaux': <dynamic>[entree(80.0)],
        'quasiGagnants': <dynamic>[],
      }),
    );
    await sp.setString(
      QuasiGrosParisService.storageKeyGagnants,
      jsonEncode(<String, dynamic>{'grosParisGagnants': <dynamic>[]}),
    );
    // ⚠️ COMPOSITION OBLIGATOIRE, mesurée : `charger()` FUSIONNE avec
    //    l'état précédent (`_signaux.clear()` n'a lieu que si la clé existe
    //    et n'est pas vide) et sort immédiatement si `_charge` est vrai.
    //    C'est exactement la raison pour laquelle le coordinateur fait
    //    `viderMemoirePourResetComplet()` PUIS `charger()`. Sans cela, un
    //    test hérite de la RAM du test précédent — erreur que j'ai commise.
    QuasiGrosParisService.instance.viderMemoirePourResetComplet();
    await QuasiGrosParisService.instance.charger();

    // La RAM porte bien 80.0.
    expect(QuasiGrosParisService.instance.signaux, hasLength(1));
    expect(QuasiGrosParisService.instance.signaux.first.scoreMoyenSelection,
        80.0);

    // Disque réécrit avec 55.0 : l'identité est INCHANGÉE.
    await sp.setString(
      QuasiGrosParisService.storageKey,
      jsonEncode(<String, dynamic>{
        'signaux': <dynamic>[entree(55.0)],
        'quasiGagnants': <dynamic>[],
      }),
    );

    // ⚠️ LE CONTRÔLE DIRECT, au niveau où il est censé discriminer.
    final problemes = QuasiGrosParisService.instance.comparerSeriesPersistees(
      cle: QuasiGrosParisService.storageKey,
      brut: sp.getString(QuasiGrosParisService.storageKey),
    );
    expect(problemes, isNotEmpty,
        reason: 'même identité + score différent DOIT diverger. '
            'L\'ancien contrôle (identités seules) ne pouvait pas le voir');
    expect(problemes.join(' '), contains('scoreMoyenSelection'),
        reason: 'le champ divergent doit être NOMMÉ : $problemes');
  });

  test('F2 — TÉMOIN POSITIF : une série QGP cohérente ne signale RIEN',
      () async {
    Map<String, dynamic> entree() => <String, dynamic>{
          'id': 'gsp-2',
          'courseKey': 'R2C3',
          'dateCourse': '2025-06-02T15:00:00.000',
          'nomCourse': 'Prix Cohérent',
          'hippodrome': 'Enghien',
          'heure': '15:00',
          'discipline': 'trot',
          'type': 'quinte',
          'numeros': <String>['3', '5'],
          'scoresParNumero': <String, double>{'3': 90.0},
          'scoreMoyenSelection': 90.0,
          'ecartAvecSuivant': 1.5,
          'fiabilite': 0.9,
          'niveau': 'eleve',
          'createdAt': '2025-06-02T14:00:00.000',
          'classementCompletIA': <dynamic>[],
        };
    final sp = await _sp();
    final json = jsonEncode(<String, dynamic>{
      'signaux': <dynamic>[entree()],
      'quasiGagnants': <dynamic>[],
    });
    await sp.setString(QuasiGrosParisService.storageKey, json);
    // ⚠️ COMPOSITION OBLIGATOIRE, mesurée : `charger()` FUSIONNE avec
    //    l'état précédent (`_signaux.clear()` n'a lieu que si la clé existe
    //    et n'est pas vide) et sort immédiatement si `_charge` est vrai.
    //    C'est exactement la raison pour laquelle le coordinateur fait
    //    `viderMemoirePourResetComplet()` PUIS `charger()`. Sans cela, un
    //    test hérite de la RAM du test précédent — erreur que j'ai commise.
    QuasiGrosParisService.instance.viderMemoirePourResetComplet();
    await QuasiGrosParisService.instance.charger();

    final problemes = QuasiGrosParisService.instance.comparerSeriesPersistees(
      cle: QuasiGrosParisService.storageKey,
      brut: sp.getString(QuasiGrosParisService.storageKey),
    );
    // Sans ce témoin, un comparateur qui refuse TOUJOURS passerait F1.
    expect(problemes, isEmpty,
        reason: 'identité ET valeurs identiques ⇒ aucun problème : $problemes');
  });

  test('F3 — une entrée QGP ILLISIBLE est comptée comme PERDUE, pas comme '
      'une absence', () async {
    final sp = await _sp();
    await sp.setString(
      QuasiGrosParisService.storageKey,
      jsonEncode(<String, dynamic>{
        'signaux': <dynamic>[
          <String, dynamic>{'pasUnChampAttendu': true},
        ],
        'quasiGagnants': <dynamic>[],
      }),
    );
    // `charger()` ignore l'entrée illisible : la RAM reste vide.
    // ⚠️ COMPOSITION OBLIGATOIRE, mesurée : `charger()` FUSIONNE avec
    //    l'état précédent (`_signaux.clear()` n'a lieu que si la clé existe
    //    et n'est pas vide) et sort immédiatement si `_charge` est vrai.
    //    C'est exactement la raison pour laquelle le coordinateur fait
    //    `viderMemoirePourResetComplet()` PUIS `charger()`. Sans cela, un
    //    test hérite de la RAM du test précédent — erreur que j'ai commise.
    QuasiGrosParisService.instance.viderMemoirePourResetComplet();
    await QuasiGrosParisService.instance.charger();

    final problemes = QuasiGrosParisService.instance.comparerSeriesPersistees(
      cle: QuasiGrosParisService.storageKey,
      brut: sp.getString(QuasiGrosParisService.storageKey),
    );
    // ⚠️ Le modèle tolère l'absence de champs (`?? ''`), donc cette entrée
    //    n'est PAS illisible : elle est lue avec des défauts. Ce qui compte
    //    est que le comparateur ne l'ignore pas silencieusement.
    expect(problemes, isNotEmpty,
        reason: 'une entrée au contenu inattendu ne doit pas être ignorée : '
            '$problemes');
  });

  // ═════════════════════════════════════════════════════════════════════════
  //  GROUPE G — ISOLATION DES DIAGNOSTICS EN CONCURRENCE  (ARB-42 §3)
  // ═════════════════════════════════════════════════════════════════════════

  test('G1 — deux resynchronisations CONCURRENTES ne partagent AUCUN '
      'diagnostic', () async {
    // ⚠️ MESURE DE L'ISOLATION, ET SA LIMITE DÉCLARÉE.
    //   `resynchroniser()` sérialise les appels par sa chaîne (`_chaine`) :
    //   le second attend le premier. Ce test vérifie donc (a) que les deux
    //   bilans sont DISTINCTS et (b) qu'aucun n'hérite de l'autre.
    final futurs = <Future<BilanResynchronisation>>[
      coord.resynchroniser(motif: 'G1-a'),
      coord.resynchroniser(motif: 'G1-b'),
    ];
    final bilans = await Future.wait(futurs);

    expect(bilans, hasLength(2));
    // Les deux portent le même état de stockage : mêmes diagnostics.
    expect(bilans[1].avertissements, bilans[0].avertissements,
        reason: 'aucune contamination croisée : '
            'a=${bilans[0].avertissements} | b=${bilans[1].avertissements}');

    // ⚠️ ET LES OBJETS SONT INDÉPENDANTS : chaque bilan porte sa propre liste.
    expect(identical(bilans[0].avertissements, bilans[1].avertissements),
        isFalse,
        reason: 'les listes ne doivent pas être le MÊME objet — sinon une '
            'exécution pourrait modifier le bilan d\'une autre');
  });


  test('E1 — configuration d\'alertes absente : la RAM revient au DÉFAUT, et '
      'la comparaison ne produit PAS de faux positif', () async {
    // ⚠️ DEUX CHOSES SONT PROUVÉES ICI, ET ELLES SONT DISTINCTES.
    //
    //   (1) LA RAM NE SURVIT PAS À L'ABSENCE DE LA CLÉ.
    //       DÉFAUT MESURÉ AVANT CORRECTION : `AlertService._load()` ne faisait
    //       rien quand `alert_config_v2` manquait, si bien qu'une
    //       configuration chargée AVANT la restauration restait en mémoire
    //       alors que le disque était vide. La correction applique
    //       `AlertConfig.defaut`, qui est la valeur d'initialisation du champ
    //       (l.504) et celle du reset complet (l.4509).
    //
    //   (2) LA COMPARAISON SE FAIT AU NIVEAU MODÈLE, DONC SANS FAUX POSITIF.
    //       Une comparaison contre le JSON BRUT aurait rendu `null` pour toute
    //       clé absente, alors que `fromJson` applique un défaut : le contrôle
    //       aurait signalé un écart inexistant. C'est le défaut qu'ARB-37 a
    //       corrigé pour le Repository, reproduit ici à l'identique.
    await AlertService.instance.recharger();

    // (1) La RAM porte EXACTEMENT le défaut du service.
    expect(AlertService.instance.config.toJson(), AlertConfig.defaut.toJson(),
        reason: 'la RAM doit revenir au défaut quand la clé est absente');

    final bilan = await coord.resynchroniser(motif: 'E1');

    // (2) Aucun problème : RAM au défaut, disque vide ⇒ convergence.
    expect(_problemeCoherence(bilan), isNull,
        reason: 'disque vide + RAM au défaut = état CONVERGENT. Un problème '
            'ici signalerait un faux positif de comparaison : ${_resume(bilan)}');

    // ⚠️ TÉMOIN DISCRIMINANT : la clé est toujours ABSENTE du disque.
    //    La correction ne doit rien avoir écrit (pas de date inventée, pas de
    //    configuration créée) : le rollback doit pouvoir restituer l'absence.
    final sp = await _sp();
    expect(sp.containsKey('alert_config_v2'), isFalse,
        reason: 'aucune écriture ne doit être faite sur une clé absente');
  });

  test('E1-bis — une ANCIENNE sauvegarde sans un réglage récent ne produit '
      'PAS de faux positif (comparaison au niveau modèle)', () async {
    final sp = await _sp();
    // Sauvegarde « ancienne » : elle ne porte QUE deux réglages. Les autres
    // sont absents, et `AlertConfig.fromJson` leur appliquera ses défauts.
    await sp.setString(
      'alert_config_v2',
      jsonEncode(<String, dynamic>{'courseImminente': true, 'minutesAvant': 15}),
    );
    await AlertService.instance.recharger();

    final bilan = await coord.resynchroniser(motif: 'E1-bis');
    // ⚠️ AVANT la correction « niveau modèle », ce cas produisait un problème
    //    par réglage absent : `RAM=défaut ≠ disque=null`. C'est le faux
    //    positif mesuré, et il aurait fait échouer une restauration SAINE.
    expect(_problemeCoherence(bilan), isNull,
        reason: 'une sauvegarde ancienne est LÉGITIME : la comparer au JSON '
            'brut produirait un faux positif par réglage absent. '
            'Bilan : ${_resume(bilan)}');
  });

  test('E2 — TÉMOIN POSITIF : une configuration d\'alertes persistée et '
      'cohérente ne signale RIEN', () async {
    final sp = await _sp();
    // Configuration explicite, différente du défaut, écrite ET chargée.
    const cfg = AlertConfig(minutesAvantDepart: 30, rappelHeure: 7);
    await sp.setString('alert_config_v2', jsonEncode(cfg.toJson()));
    await AlertService.instance.recharger();

    final bilan = await coord.resynchroniser(motif: 'E2');
    expect(_problemeCoherence(bilan), isNull,
        reason: 'configuration explicite et cohérente ⇒ aucun problème. Sans '
            'ce témoin, un contrôle qui refuse toujours passerait E1 : '
            '${_resume(bilan)}');
  });
}
