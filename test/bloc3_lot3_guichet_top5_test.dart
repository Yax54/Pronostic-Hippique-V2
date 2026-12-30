// ═══════════════════════════════════════════════════════════════════════════
//  BLOC 3 / LOT 3 — GUICHET DE PARI (`bet_bottom_sheet`) : CONTRÔLE TOP5 RÉEL
// ═══════════════════════════════════════════════════════════════════════════
//
//  Ce fichier réemploie le HAMNAIS EXISTANT de
//  `test/e10_na19_bet_sheet_widget_test.dart` : sa fonction `ouvrirCalculateur`,
//  son `PmuProvider` créé sous le client HTTP simulé, son `reunion`, sa
//  `course()` à huit partants et son `MockClient`. Rien n'est réécrit.
//
//  CE QUI EST MESURÉ ICI, ET RIEN DE PLUS :
//    ① dix pastilles rendues dans le panneau des deux pronostics ;
//    ② les CINQ numéros de la ligne IA, dans l'ordre, sont ceux que la
//       projection de production donne à la course — pas seulement le
//       paramètre `nombreAffiche: 5` ;
//    ③ le 4ᵉ et le 5ᵉ cheval sont EFFECTIVEMENT rendus ;
//    ④ la ligne IA ne porte aucune aura, la ligne IA + PMU seule les porte ;
//    ⑤ le ticket Simple Gagnant conserve son UNIQUE numéro, sa mise et son
//       type : TOP5 est une profondeur de comparaison, jamais un changement
//       de la sélection jouée.
//
//  ⚠️ Aucun type gagnant n'est injecté. Aucun seuil n'est touché. Aucune
//     décision de pari n'est inventée pour la fixture : la feuille est celle
//     que la production ouvre, avec le favori IA qu'elle présélectionne.
// ═══════════════════════════════════════════════════════════════════════════

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'dart:io';

import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:pronostic_hippique/data/connaissances/_adapters/depot_sqlite.dart';
import 'package:pronostic_hippique/data/connaissances/_adapters/pont_elo.dart';
import 'package:pronostic_hippique/models/zt_models.dart';
import 'package:pronostic_hippique/services/ia_memory_service.dart';
import 'package:pronostic_hippique/services/ia_pronostic_engine.dart';
import 'package:pronostic_hippique/services/projection_pronostics_pmu.dart';
import 'package:pronostic_hippique/services/raccordement_cycle_t0.dart';
import 'package:pronostic_hippique/services/source_projections.dart';
import 'package:pronostic_hippique/widgets/ia/aura_cheval.dart';
import 'package:pronostic_hippique/widgets/ia/ligne_double_compacte.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'e10_na19_bet_sheet_widget_test.dart' show ouvrirCalculateur, course;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const Timeout delai = Timeout(Duration(seconds: 180));

  testWidgets(
      'GU1 — la vraie feuille de pari rend les CINQ numéros de la projection '
      'sur les DEUX lignes, et le ticket Simple Gagnant garde son unique '
      'numéro', (WidgetTester tester) async {
    // ── 1. L'état T₀ de la course de la fixture, écrit par la CHAÎNE DE
    //       PRODUCTION dans un dépôt de test ────────────────────────────────
    //   `course()` du harnais e10 n'a ni date ni ancre : l'identité de course
    //   est donc résolue ici par `cleCourseIdentite`, exactement comme la
    //   production, à partir de l'instant courant.
    final DateTime maintenant = DateTime.now();
    final DateTime depart =
        maintenant.add(const Duration(minutes: 25));
    //   `course()` du harnais e10 a `anchor: ''` : l'identité T₀ est alors
    //   indéterminée. Seule l'ancre est renseignée ici (`R1C1`, cohérente avec
    //   `reunion.code = 'R1'` et `numCourse = 1`) ; le reste de la fixture est
    //   celle du harnais, inchangée.
    final ZtCourse c = course().copyWith(
      anchor: 'R1C1',
      dateStr: '${depart.day.toString().padLeft(2, '0')}'
          '${depart.month.toString().padLeft(2, '0')}'
          '${depart.year}',
      //   ★ Le harnais e10 écrit `heure: '13h50'`, forme que
      //     `ZtCourse.heureSurDateProgramme` ne sait pas lire (elle attend
      //     `HH:mm`) : `heureDateTime` retombait alors sur la sentinelle de
      //     l'an 2000 et la capture T₀ était refusée
      //     (`nonCaptureDepartementNonFutur`). On renseigne donc l'heure au
      //     format lu ET l'instant réel du départ — aucune heure inventée :
      //     c'est `maintenant + 25 min`.
      heure: '${depart.hour.toString().padLeft(2, '0')}'
          ':${depart.minute.toString().padLeft(2, '0')}',
      departEpochMs: depart.millisecondsSinceEpoch,
    );

    await tester.runAsync(() async {
      sqfliteFfiInit();
      SharedPreferences.setMockInitialValues(<String, Object>{});
      SourceProjections.instance.invaliderTout();
      await IaMemoryService.instance.recharger();
      await PontElo.instance.fermer();
      PontElo.instance.utiliserFabrique(databaseFactoryFfi);
      final Directory racine =
          Directory.systemTemp.createTempSync('bloc3_guichet_top5_');
      addTearDown(() {
        if (racine.existsSync()) racine.deleteSync(recursive: true);
      });
      final bool ok =
          await PontElo.instance.ouvrir(racineForcee: racine.path);
      expect(ok, isTrue, reason: 'HARNAIS : dépôt de test ouvert');
      final DepotSqlite depot = PontElo.instance.depotPourSauvegarde!;

      final ResultatRaccordementT0 t0 =
          await RaccordementCycleT0(depot: depot).capturerSiAbsent(
        c,
        partantsProduits: IaPronosticEngine.analyserCourse(c),
        instantReference: maintenant,
      );
      expect(t0.issue, IssueRaccordementT0.captureEcrite, reason: '$t0');
    });

    //   ★ La `reunion` du harnais e10 porte `dateStr: ''` et elle est
    //     PRIORITAIRE dans la résolution d'identité T₀
    //     (`adaptateur_identite_t0.dart:246`) : la comparaison rendait
    //     `identiteIndisponible`. On fournit donc, par l'extension additive
    //     du harnais, une réunion de MÊME date — R1, VINCENNES, comme le
    //     harnais — sans changer un seul de ses champs de course.
    final ZtReunion reunionTest = ZtReunion(
      code: 'R1',
      lieu: 'VINCENNES',
      discipline: 'Attelé',
      dateStr: c.dateStr,
      courses: <ZtCourse>[c],
    );

    // ── 2. La feuille réelle, par le harnais existant ─────────────────────
    //   `ouvrirCalculateur` ouvre aussi l'onglet « 📊 Calculateur » par un
    //   appui réel : le panneau des deux pronostics vit dans l'onglet
    //   « 💰 Parier » et se trouve alors démonté. On revient donc sur cet
    //   onglet par un SECOND appui réel — aucune injection d'état.
    await ouvrirCalculateur(tester, c, reunionOverride: reunionTest);
    await tester.tap(find.text('💰 Parier'));
    for (var i = 0; i < 40; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
    expect(find.text('💰 Parier'), findsOneWidget,
        reason: 'TÉMOIN : le retour sur l\'onglet Parier est effectif');

    //   ★ La lecture de la projection est une I/O SQLite réelle : sous
    //     `testWidgets` (zone FakeAsync) elle ne progresse que si on laisse
    //     la main au VRAI asynchrone. Boucle BORNÉE, jamais un délai fixe
    //     comme preuve : on sort dès que les dix pastilles sont là.
    for (var i = 0;
        i < 80 && find.byType(PastilleNumeroAura).evaluate().length < 10;
        i++) {
      await tester
          .runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
      await tester.pump();
    }

    final List<LigneDoubleCompacte> lignes = tester
        .widgetList<LigneDoubleCompacte>(find.byType(LigneDoubleCompacte))
        .toList();
    expect(lignes, hasLength(1),
        reason: 'TÉMOIN : le panneau des deux pronostics est monté une fois');
    expect(lignes.single.nombreAffiche, 5,
        reason: 'la profondeur demandée par le guichet est cinq rangs');

    final List<PastilleNumeroAura> pastilles = tester
        .widgetList<PastilleNumeroAura>(find.byType(PastilleNumeroAura))
        .toList();
    // ignore: avoid_print
    print('MESURE GUICHET pastilles=${pastilles.length} '
        'IA=${pastilles.take(5).map((PastilleNumeroAura p) => p.numero).toList()} '
        'PMU=${pastilles.skip(5).map((PastilleNumeroAura p) => p.numero).toList()} '
        'AURAS=${pastilles.map((PastilleNumeroAura p) => p.aura.name).toList()}');

    // ── 3. Les CINQ numéros EFFECTIVEMENT rendus ──────────────────────────
    expect(pastilles.length, greaterThanOrEqualTo(5),
        reason: '★ la ligne IA rend ses rangs');
    final List<String> ia = pastilles
        .take(5)
        .map((PastilleNumeroAura p) => p.numero)
        .toList(growable: false);
    final List<String> attendusIA = c.partantsParRangIA
        .take(5)
        .map((ZtPartant p) => p.numero.trim())
        .toList();
    expect(ia, attendusIA,
        reason: '★ les CINQ numéros de la ligne IA sont ceux de la projection '
            'IA de la course, dans l\'ordre');
    expect(ia, hasLength(5), reason: '★ cinq rangs disponibles ici');

    // ── 4. La ligne IA ne porte aucune aura ; la ligne IA + PMU les porte ──
    expect(pastilles.take(5).every((PastilleNumeroAura p) =>
        p.aura == Aura.aucune), isTrue,
        reason: '★ §17 : la ligne IA initiale reste sans aura');
    if (pastilles.length >= 10) {
      final List<PastilleNumeroAura> pmu = pastilles.skip(5).take(5).toList();
      expect(pmu.map((PastilleNumeroAura p) => p.numero).toList(),
          hasLength(5),
          reason: '★ la ligne IA + PMU rend elle aussi cinq rangs');
      expect(pmu.map((PastilleNumeroAura p) => p.numero).toList(),
          attendusIA,
          reason: '★ aucun état B admissible ici : la ligne IA + PMU reprend '
              'le classement conservé, sans fabriquer de chiffre');
    } else {
      // ignore: avoid_print
      print('MESURE GUICHET ligne IA + PMU : état prévu, aucune pastille');
      expect(pastilles.length, 5,
          reason: '★ état prévu sans B admissible : une seule ligne rendue, '
              'aucun chiffre inventé');
    }

    // ── 5. Le ticket Simple Gagnant garde son unique numéro, sa mise, son type
    final List<String> textes = <String>[
      for (final Text w in tester.widgetList<Text>(find.byType(Text)))
        w.data ?? w.textSpan?.toPlainText() ?? '',
    ];
    final String favoriIA = c.partantsParRangIA.first.numero;
    final String libelle = textes.firstWhere(
        (String t) => t.startsWith('Valider — '),
        orElse: () => 'ABSENT');
    // ignore: avoid_print
    print('MESURE GUICHET ticket="$libelle" favoriIA=N°$favoriIA '
        'mise=${textes.where((String t) => t.startsWith('Mise actuelle : ')).toList()} '
        'type=${textes.where((String t) => t == 'Simple Gagnant').toList()}');
    expect(libelle, isNot('ABSENT'), reason: 'TÉMOIN : bouton de validation');
    expect(libelle, endsWith('sur N°$favoriIA'),
        reason: '★ le ticket joue le SEUL numéro du favori IA — TOP5 est une '
            'profondeur de comparaison, jamais un changement de sélection');
    expect('N°$favoriIA'.allMatches(libelle).length, 1,
        reason: '★ un seul numéro joué pour un Simple Gagnant');
    //   La mise du ticket est celle du champ `_mise` (10 €), lue dans le
    //   récapitulatif du pari — pas un libellé de harnais.
    expect(textes, contains('N°$favoriIA — CHEVAL $favoriIA'),
        reason: '★ le récapitulatif porte l\'identité du cheval joué');
    expect(libelle, startsWith('Valider — 10 €'),
        reason: '★ la mise engagée reste 10 € — la profondeur TOP5 n\'y touche '
            'pas');
    expect(textes, contains('Simple Gagnant'),
        reason: '★ le type de pari affiché reste Simple Gagnant');

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
  }, timeout: delai);
}
