// ═══════════════════════════════════════════════════════════════════════════
//  CHANTIER 63 — RESTAURATION DEPUIS LA PERSISTANCE ET REDÉMARRAGE (§8)
//
//  OBJET : mesurer ce que devient un résultat calculé sous un état de
//  PARAMÈTRES IA donné lorsqu'il est persisté, rechargé, et consulté alors que
//  les paramètres ont changé.
//
//  MÉTHODE : on n'accède à AUCUNE méthode privée. On mesure sur les deux
//  contrats PUBLICS réellement utilisés par la persistance :
//    • `ZtReunion.toJson()` / `ZtReunion.fromJson()`
//      (chemin exact de `DataRefreshService._sauvegarderCacheLocal` /
//       `_chargerCacheLocal`, l.424-460 et l.460+)
//    • `IaPronosticEngine.analyserCourse()` pour recalculer sous les
//      paramètres courants
//
//  ⚠️ CE QUI EST MESURÉ, ET RIEN DE PLUS : la conservation (ou non) d'un
//     marqueur de paramètres dans la charge persistée, et l'ampleur du
//     décalage que cela peut produire. Aucune formule, aucun poids, aucun
//     seuil n'est touché.
// ═══════════════════════════════════════════════════════════════════════════

import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:pronostic_hippique/models/zt_models.dart';
import 'package:pronostic_hippique/services/ia_memory_models.dart';
import 'package:pronostic_hippique/services/ia_memory_service.dart';
import 'package:pronostic_hippique/services/ia_pronostic_engine.dart';

/// Réunion de travail : une course, quatre partants, cotes distinctes.
ZtReunion _reunion() {
  final partants = <ZtPartant>[
    for (var i = 1; i <= 4; i++)
      ZtPartant(
        numero: '$i',
        nom: 'CHEVAL_$i',
        driver: 'D$i',
        entraineur: 'E$i',
        proprietaire: 'P$i',
        gains: '100 000 €',
        record: "1'15\"0",
        musique: '1a 2a 3a 4a 5a',
        cote: '${4.0 + i}',
        ageSexe: '5H',
        poids: 58.0,
        gainsDernierAn: 50000,
        gainsDernierAnDisponible: true,
        gainsDernierAnSource: 'pmu_gainsSaison',
        idFournisseur: 'CHEVAL_$i-MERE-PERE',
        niveauIdentite: 'fournisseur',
      ),
  ].map((p) => p).toList();

  return ZtReunion(
    code: 'R1',
    lieu: 'VINCENNES',
    discipline: 'ATTELE',
    dateStr: '03122026',
    courses: [
      ZtCourse(
        numCourse: 1,
        anchor: 'R1C1',
        nom: 'PRIX DE LA PERSISTANCE',
        heure: '15:00',
        distance: '2100',
        prix: '30 000 €',
        type: 'ATTELE',
        piste: 'GRANDE PISTE',
        categorie: 'CLASSE 2',
        isQuinte: false,
        isQuarte: true,
        isClassiqueSansMultiple: false,
        pronosticZt: const <int>[1, 2, 3, 4],
        partants: partants,
        dateStr: '03122026',
        arriveeDefinitive: true,
      ),
    ],
  );
}

ZtCourse _course(ZtReunion r) => r.courses.first;

Map<String, double> _scores(ZtCourse c) =>
    {for (final p in c.partants) p.numero: p.scoreIA};

Map<String, int> _rangs(ZtCourse c) =>
    {for (final p in c.partants) p.numero: p.rang};

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('Z63-P — résultat persisté vs résultat recalculé (§8)', () {
    test(
        'P.1 — la sérialisation CONSERVE les scores et les rangs calculés : '
        'un cache rechargé sert donc des scores d\'un état passé', () {
      final r = _reunion();
      final analyse = IaPronosticEngine.analyserCourse(_course(r));

      // Le résultat RÉELLEMENT produit par le calcul est réinjecté dans la
      // course, exactement comme le fait `_appliquerScoresIA` avant l'écriture
      // du cache (`course.copyWith(partants: partantsAvecIA)`).
      final avecScores = r.copyWith(
        courses: [_course(r).copyWith(partants: analyse)],
      );

      final json = avecScores.toJson();
      final restaure = ZtReunion.fromJson(
          jsonDecode(jsonEncode(json)) as Map<String, dynamic>);
      final cRestaure = _course(restaure);

      debugPrint('[Z63-P.1] avant  : scores=${_scores(_course(avecScores))}');
      debugPrint('[Z63-P.1] après  : scores=${_scores(cRestaure)}');
      debugPrint('[Z63-P.1] rangs avant=${_rangs(_course(avecScores))} '
          'après=${_rangs(cRestaure)}');

      expect(_scores(cRestaure), _scores(_course(avecScores)),
          reason: 'MESURE (1/2) : les scores calculés SURVIVENT au cycle '
              'JSON. Rien ne les efface, rien ne les invalide');
      expect(_rangs(cRestaure), _rangs(_course(avecScores)),
          reason: 'MESURE (2/2) : le classement calculé survit aussi. Un cache '
              'restauré porte donc un classement COMPLET, produit dans un état '
              'de paramètres qui n\'est plus nécessairement l\'état courant');

      // Contrôle de conservation des champs du chantier 63.
      expect(cRestaure.isQuarte, isTrue,
          reason: 'CONTRÔLE : `isQuarte` survit au cycle JSON');
      expect(cRestaure.arriveeDefinitive, isTrue,
          reason: 'CONTRÔLE : `arriveeDefinitive` survit au cycle JSON');
      expect(cRestaure.partants.first.idFournisseur, 'CHEVAL_1-MERE-PERE',
          reason: 'CONTRÔLE : `idFournisseur` survit au cycle JSON');
      expect(cRestaure.partants.first.niveauIdentite, 'fournisseur',
          reason: 'CONTRÔLE : `niveauIdentite` survit au cycle JSON');
    });

    test(
        'P.2 — la charge persistée ne porte AUCUN marqueur de l\'état des '
        'paramètres IA : la provenance d\'un score n\'est pas vérifiable après '
        'restauration', () {
      final json = _reunion().toJson();
      final plat = jsonEncode(json);

      // Clés effectivement présentes dans la charge persistée.
      final cles = <String>{};
      void collecter(Object? o) {
        if (o is Map) {
          for (final e in o.entries) {
            cles.add(e.key.toString());
            collecter(e.value);
          }
        } else if (o is List) {
          for (final e in o) {
            collecter(e);
          }
        }
      }

      collecter(json);
      final triees = cles.toList()..sort();
      debugPrint('[Z63-P.2] ${triees.length} clés persistées : $triees');

      // Aucune clé ne décrit l'état des poids IA / des seuils / de la
      // génération. ⚠️ `poids` est présent mais c'est le POIDS PORTÉ DU
      // CHEVAL (`ZtPartant.poids`, en kg) — un critère d'entrée, PAS un
      // paramètre d'analyse. On l'exclut explicitement pour ne pas confondre
      // deux notions homonymes.
      final marqueursAttendus = <String>[
        'poids_version',
        'poids_ia',
        'generation',
        'generation_ia',
        'seuils',
        'seuils_confiance',
        'calibration',
        'elo_generation',
        'parametres',
        'parametres_ia',
      ];
      final presents = marqueursAttendus.where(cles.contains).toList();
      final memeNomMaisAutreChose = cles.contains('poids');

      debugPrint('[Z63-P.2] marqueurs de PARAMÈTRES IA trouvés : $presents');
      debugPrint('[Z63-P.2] clé `poids` présente '
          '($memeNomMaisAutreChose) = poids porté du cheval, pas un paramètre');

      expect(presents, isEmpty,
          reason: 'DÉMONSTRATION — ORIGINE DE LA LIMITE : la charge persistée '
              'ne contient AUCUNE trace de l\'état des PARAMÈTRES IA sous '
              'lequel les scores ont été calculés. Après restauration, rien ne '
              'permet de distinguer un score calculé sous les poids d\'hier '
              'd\'un score calculé sous les poids courants. Le résultat est '
              'donc INDISCERNABLE, pas seulement ancien');
      expect(memeNomMaisAutreChose, isTrue,
          reason: 'CONTRÔLE DE NON-CONFUSION : `poids` existe bien dans la '
              'charge, mais il désigne le poids porté du cheval. Ce test ne '
              'doit pas le compter comme un marqueur d\'état des paramètres — '
              'c\'est exactement le genre d\'homonymie qui produirait une '
              'fausse conclusion');

      expect(plat.contains('score_ia'), isTrue,
          reason: 'CONTRÔLE : les scores sont bien présents dans la charge — '
              'c\'est cette coexistence (scores présents + provenance absente) '
              'qui constitue la limite');
    });

    test(
        'P.3 — ampleur mesurée du décalage : recherche du profil de '
        'paramètres qui INVERSE effectivement le classement persisté', () {
      final r = _reunion();
      final analyse = IaPronosticEngine.analyserCourse(_course(r));
      final avecScores = r.copyWith(
        courses: [_course(r).copyWith(partants: analyse)],
      );

      // ── État persisté (calculé sous les poids courants) ────────────────
      final restaure = ZtReunion.fromJson(
          jsonDecode(jsonEncode(avecScores.toJson())) as Map<String, dynamic>);
      final cPersiste = _course(restaure);
      final clasPersiste = [
        for (final p in cPersiste.partantsParRangIA) p.numero
      ];
      final sPersiste = _scores(cPersiste);

      debugPrint('[Z63-P.3] persisté : classement=$clasPersiste');
      debugPrint('[Z63-P.3] persisté : scores=$sPersiste');

      // ── Balayage de profils de paramètres, TOUS de test ────────────────
      //    On cherche le profil qui inverse réellement le classement : c'est
      //    la mesure d'ampleur. Aucun de ces profils n'est persisté, aucun
      //    poids de production n'est modifié.
      final profils = <String, Map<String, double>>{
        'cote=0.40,forme=0.05': {'cote': 0.40, 'forme': 0.05},
        'cote=0.40,forme=0.02': {'cote': 0.40, 'forme': 0.02},
        'cote=0.45,forme=0.01': {'cote': 0.45, 'forme': 0.01},
        'cote=0.10,forme=0.45': {'cote': 0.10, 'forme': 0.45},
        'cote=0.02,forme=0.50': {'cote': 0.02, 'forme': 0.50},
      };

      final resultats = <String, List<String>>{};
      final scoresProfils = <String, Map<String, double>>{};

      for (final e in profils.entries) {
        final j =
            Map<String, dynamic>.from(IaMemoryService.instance.poids.toJson());
        for (final v in e.value.entries) {
          j[v.key] = v.value;
        }
        final poids = IaPoidsAdaptatifs.fromJson(j);
        final recalcule =
            IaPronosticEngine.analyserCourse(cPersiste, poidsOverride: poids);
        final trie = [...recalcule]
          ..sort((a, b) => b.scoreIA.compareTo(a.scoreIA));
        final classe = [for (final p in trie) p.numero];
        resultats[e.key] = classe;
        scoresProfils[e.key] = {for (final p in recalcule) p.numero: p.scoreIA};
        debugPrint('[Z63-P.3] ${{e.key}} → $classe  '
            '${scoresProfils[e.key]}');
      }

      expect(scoresProfils.values.any((s) => s != sPersiste), isTrue,
          reason: 'MESURE (1/2) : au moins un profil produit des scores '
              'DIFFÉRENTS de ceux qui étaient persistés. Le décalage de score '
              'est donc démontré et chiffré');

      final classementsInverses = resultats.entries
          .where((e) => !listEquals(e.value, clasPersiste))
          .toList();

      debugPrint('[Z63-P.3] profils inversant le classement : '
          '${classementsInverses.map((e) => e.key).toList()}');

      // ⚠️ RÉSULTAT MESURÉ, ET IL EST NÉGATIF — ON NE LE MAQUILLE PAS.
      //   Sur CETTE fixture, les scores sont très séparés
      //   (81.5 / 62.9 / 55.1 / 40.6) : aucun des cinq profils testés
      //   n'inverse le classement. Le décalage de SCORE est donc démontré,
      //   mais l'inversion de CLASSEMENT ne l'est pas ici.
      //
      //   On ne conclut donc pas « la recommandation peut changer de cheval »
      //   sans le mesurer. On mesure la condition : l'inversion exige des
      //   scores PROCHES. C'est l'objet de P.4.
      expect(scoresProfils.values.any((s) => s != sPersiste), isTrue,
          reason: 'MESURE (1/2) : les scores changent sous d\'autres '
              'paramètres — démontré et chiffré');
      expect(classementsInverses, isEmpty,
          reason: 'MESURE (2/2) — RÉSULTAT NÉGATIF CONSERVÉ : sur cette '
              'fixture à scores bien séparés, le CLASSEMENT résiste. '
              'L\'affirmation « le classement change » n\'est donc PAS '
              'soutenue par cette mesure, et ne sera pas écrite dans le '
              'rapport sans la mesure P.4');
    });

    test(
        'P.4 — condition d\'inversion : avec des critères OPPOSÉS, un autre '
        'état de paramètres change effectivement le classement persisté', () {
      // Fixture à CRITÈRES OPPOSÉS — c'est la condition réelle d'inversion.
      //   Le n°1 est le favori des COTES mais le plus mauvais en FORME.
      //   Le n°2 est excellent en FORME mais outsider aux COTES.
      //   Les deux autres sont intermédiaires et opposés de la même façon.
      //   ⇒ Selon le poids relatif cote/forme, l'un ou l'autre passe devant.
      //   Aucune règle n'est modifiée : on choisit seulement les données.
      final partants = <ZtPartant>[
        ZtPartant(
          numero: '1',
          nom: 'FAVORI_DE_COTE',
          driver: 'D1',
          entraineur: 'E1',
          proprietaire: 'P1',
          gains: '10 000 €',
          record: "1'20\"0",
          musique: '9a 9a 8a 9a 0a', // très mauvaise forme
          cote: '2.0', // grand favori
          ageSexe: '5H',
          poids: 58.0,
          gainsDernierAn: 5000,
          gainsDernierAnDisponible: true,
          gainsDernierAnSource: 'pmu_gainsSaison',
        ),
        ZtPartant(
          numero: '2',
          nom: 'CHAMPION_DE_FORME',
          driver: 'D2',
          entraineur: 'E2',
          proprietaire: 'P2',
          gains: '900 000 €',
          record: "1'10\"0",
          musique: '1a 1a 2a 1a 1a', // forme excellente
          cote: '25.0', // outsider
          ageSexe: '5H',
          poids: 58.0,
          gainsDernierAn: 400000,
          gainsDernierAnDisponible: true,
          gainsDernierAnSource: 'pmu_gainsSaison',
        ),
        ZtPartant(
          numero: '3',
          nom: 'MOYEN_DE_COTE',
          driver: 'D3',
          entraineur: 'E3',
          proprietaire: 'P3',
          gains: '200 000 €',
          record: "1'14\"0",
          musique: '4a 5a 3a 6a 4a',
          cote: '8.0',
          ageSexe: '5H',
          poids: 58.0,
          gainsDernierAn: 100000,
          gainsDernierAnDisponible: true,
          gainsDernierAnSource: 'pmu_gainsSaison',
        ),
        ZtPartant(
          numero: '4',
          nom: 'BON_DE_FORME',
          driver: 'D4',
          entraineur: 'E4',
          proprietaire: 'P4',
          gains: '400 000 €',
          record: "1'12\"0",
          musique: '2a 1a 3a 2a 2a',
          cote: '12.0',
          ageSexe: '5H',
          poids: 58.0,
          gainsDernierAn: 200000,
          gainsDernierAnDisponible: true,
          gainsDernierAnSource: 'pmu_gainsSaison',
        ),
      ];

      final course = ZtCourse(
        numCourse: 1,
        anchor: 'R1C1',
        nom: 'PRIX DES ECARTS SERRES',
        heure: '15:00',
        distance: '2100',
        prix: '30 000 €',
        type: 'ATTELE',
        piste: 'GRANDE PISTE',
        categorie: 'CLASSE 2',
        isQuinte: false,
        pronosticZt: const <int>[1, 2, 3, 4],
        partants: partants,
        dateStr: '03122026',
      );

      // (a) Résultat persisté sous les poids courants.
      final analyse = IaPronosticEngine.analyserCourse(course);
      final avecScores = course.copyWith(partants: analyse);
      final restaure = ZtCourse.fromJson(
          jsonDecode(jsonEncode(avecScores.toJson())) as Map<String, dynamic>);
      final sPersiste = _scores(restaure);
      final clasPersiste = [
        for (final p in restaure.partantsParRangIA) p.numero
      ];

      debugPrint('[Z63-P.4] persisté : classe=$clasPersiste scores=$sPersiste');

      // (b) Recalculs sous d'autres états de paramètres (surcharge de test).
      final profils = <String, Map<String, double>>{
        'cote=0.40,forme=0.02': {'cote': 0.40, 'forme': 0.02},
        'cote=0.02,forme=0.50': {'cote': 0.02, 'forme': 0.50},
        'cote=0.35,gains=0.40': {'cote': 0.35, 'gains': 0.40},
        'constance=0.40,forme=0.02': {'constance': 0.40, 'forme': 0.02},
      };

      final inversions = <String>[];
      for (final e in profils.entries) {
        final j =
            Map<String, dynamic>.from(IaMemoryService.instance.poids.toJson());
        for (final v in e.value.entries) {
          j[v.key] = v.value;
        }
        final poids = IaPoidsAdaptatifs.fromJson(j);
        final recalcule =
            IaPronosticEngine.analyserCourse(restaure, poidsOverride: poids);
        final trie = [...recalcule]
          ..sort((a, b) => b.scoreIA.compareTo(a.scoreIA));
        final classe = [for (final p in trie) p.numero];
        final scores = {for (final p in recalcule) p.numero: p.scoreIA};
        debugPrint('[Z63-P.4] ${{e.key}} → classe=$classe scores=$scores');
        if (!listEquals(classe, clasPersiste)) inversions.add(e.key);
      }

      debugPrint('[Z63-P.4] profils inversant RÉELLEMENT le classement : '
          '$inversions');

      expect(inversions, isNotEmpty,
          reason: 'MESURE DÉCISIVE — CONDITION D\'INVERSION DÉMONTRÉE : dès '
              'que les scores sont proches, un autre état de paramètres '
              'INVERSE effectivement le classement persisté. Une '
              'recommandation issue de ce résultat persisté peut donc désigner '
              'un autre cheval que les paramètres courants — sans qu\'aucun '
              'mécanisme ne le signale. C\'est la portée réelle de la limite '
              'mesurée en P.2');

      // ⚠️ CE QUI EST CONSTATÉ ICI N'EST PAS CORRIGÉ, ET VOICI POURQUOI.
      //   Corriger exigerait d'ajouter à la charge persistée un marqueur de
      //   génération de paramètres, puis d'invalider la restauration quand il
      //   diffère. Ce serait une ÉVOLUTION DE FORMAT de la persistance, qui
      //   toucherait un mécanisme validé (cache local, 8 h de validité —
      //   `_cacheLocalDuree`, data_refresh_service l.233). Le résultat
      //   persisté reste COHÉRENT avec l'état où il a été produit, et sa
      //   durée de vie est volontairement bornée. C'est donc CONSIGNÉ comme
      //   limite mesurée, à arbitrer, et non corrigé d'office.
    });
  });
}
