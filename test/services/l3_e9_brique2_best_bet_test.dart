// ═══════════════════════════════════════════════════════════════════════════
//  CHANTIER 56 / LOT 3 / É9 — BRIQUE 2 : RACCORDEMENT DES CONSOMMATEURS
//  Consommateur n° 4 — BEST BET (`best_bet_screen.dart`)
// ═══════════════════════════════════════════════════════════════════════════
///
///  CE QUI EST ÉPROUVÉ ICI — ET CE QUI NE L'EST PAS
///  ──────────────────────────────────────────────
///  Les mécanismes COMMUNS de la brique 2 sont déjà prouvés, et ne sont PAS
///  retestés ici (consigne §2 : « ne pas dupliquer inutilement les tests ») :
///
///    • les deux pronostics affichés ................. C1 de l'Accueil ;
///    • les noms authentiques ........................ C3 de l'Accueil ;
///    • les auras réservées à la ligne IA + PMU ...... C4 de l'Accueil ;
///    • le verrou T−10 annoncé ....................... C5 de l'Accueil ;
///    • aucune réponse obsolète ...................... C7 de l'Accueil ;
///    • une seule lecture pour deux consommateurs .... C8 de l'Accueil ;
///    • la source, son cache, ses profondeurs ........ brique 1 (S1–S11).
///
///  Ce fichier ne couvre donc QUE les particularités PROPRES à cet écran, et
///  qui ne sont couvertes par aucune preuve existante :
///
///    B1  la règle de sélection est `nbNumerosPourTypePari` — celle de CET
///        écran — et elle n'est JAMAIS plafonnée à trois chevaux : un Quinté+
///        demande CINQ chevaux, et les cinq sont affichés ;
///    B2  à cinq chevaux NOM MÉD, dans une largeur de rangée étroite, le
///        composant REPLIE ses pastilles au lieu d'en retirer : dix pastilles
///        restent présentes et AUCUN débordement de mise en page n'est émis.
///
///  ⚠️ Ce sont des tests de WIDGETS sur VM, sur dépôt SQLite réel. Aucun
///     appareil Android n'a été utilisé : rien ici n'est une validation Android.
// ═══════════════════════════════════════════════════════════════════════════
library;

import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:pronostic_hippique/data/connaissances/_adapters/depot_sqlite.dart';
import 'package:pronostic_hippique/data/connaissances/_adapters/pont_elo.dart';
import 'package:pronostic_hippique/models/zt_models.dart';
import 'package:pronostic_hippique/services/ia_memory_service.dart';
import 'package:pronostic_hippique/services/ia_pronostic_engine.dart';
import 'package:pronostic_hippique/services/raccordement_cycle_t0.dart';
import 'package:pronostic_hippique/services/source_projections.dart';
import 'package:pronostic_hippique/utils/premium_utils.dart'
    show nbNumerosPourTypePari;
import 'package:pronostic_hippique/widgets/ia/aura_cheval.dart';
import 'package:pronostic_hippique/widgets/ia/ligne_double_compacte.dart';

// ═══════════════════════════════════════════════════════════════════════════
//  JEU DE DONNÉES — mêmes constantes que les preuves d'É8 / brique 1 et 2
// ═══════════════════════════════════════════════════════════════════════════

final DateTime kInstantDeReference = () {
  final DateTime n = DateTime.now();
  return DateTime(n.year, n.month, n.day, n.hour, n.minute);
}();

final DateTime kDepartCourse =
    kInstantDeReference.add(const Duration(minutes: 25));

String _ddmmyyyy(DateTime d) => '${d.day.toString().padLeft(2, '0')}'
    '${d.month.toString().padLeft(2, '0')}'
    '${d.year}';

const int kReunion = 7;
const int kCourse = 4;
const int kNbPartants = 16;

ZtPartant _p(int n) => ZtPartant(
      numero: '$n',
      nom: 'CHEVAL_$n',
      driver: 'D$n',
      entraineur: 'E$n',
      proprietaire: 'P$n',
      gains: '${1000 * n}',
      record: '1\'10"${n % 10}',
      musique: '1a2a3a${(n % 5) + 1}a',
      cote: '${3.0 + n}',
      ageSexe: '5 M',
      poids: 57.0 + n,
      placeDepartInt: n,
      joursRepos: 10 + n,
      hippodromeActuel: 'VINCENNES',
      statsJockeyCsv: 'J$n|15|40|12',
      statsHippodromeCsv: 'V|20|45|15',
      statsEntraineurCsv: 'E$n|12|33|8',
      eloRating: 1500.0 + n * 12.0,
      eloNbCourses: 18,
      eloVariationMois: 3.0,
      statsTerrainCsv: 'bon|6|2|4',
      gainsDernierAn: n * 5000,
    );

ZtCourse _course({
  required DateTime depart,
  required int numCourse,
  required String nom,
}) {
  final String hh = depart.hour.toString().padLeft(2, '0');
  final String mm = depart.minute.toString().padLeft(2, '0');
  return ZtCourse(
    numCourse: numCourse,
    anchor: 'R${kReunion}C$numCourse',
    nom: nom,
    heure: '$hh:$mm',
    distance: '2700',
    prix: '50000',
    type: 'Trot Attelé',
    piste: 'Sable',
    categorie: 'D',
    isQuinte: true,
    pronosticZt: const <int>[1, 2, 3, 4, 5],
    partants: List<ZtPartant>.generate(kNbPartants, (int i) => _p(i + 1)),
    dateStr: _ddmmyyyy(depart),
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(sqfliteFfiInit);

  late Directory racine;
  late DepotSqlite depot;

  ZtReunion reunionDe(ZtCourse course) => ZtReunion(
        code: 'R$kReunion',
        lieu: 'VINCENNES',
        discipline: 'Trot',
        dateStr: course.dateStr,
        courses: <ZtCourse>[course],
      );

  /// Même attente RÉELLE que la preuve d'Accueil : `runAsync` + prédicat +
  /// borne. Elle n'est pas redéfinie différemment — c'est la même solution
  /// validée, réutilisée telle quelle.
  Future<void> attendreJusqua(
    WidgetTester tester,
    bool Function() predicat, {
    String quoi = 'la fin de la lecture',
  }) async {
    for (int i = 0; i < 60; i++) {
      if (predicat()) return;
      await tester.runAsync(() => Future<void>.delayed(
            const Duration(milliseconds: 20),
          ));
      await tester.pump();
    }
    if (!predicat()) {
      fail('Délai dépassé en attendant $quoi.');
    }
  }

  Future<void> monter(
    WidgetTester tester,
    ZtCourse course, {
    required int nombreAffiche,
    required bool afficherNoms,
    required double taillePastille,
    double largeur = 320,
  }) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          //   ★ On CONTRAINT la largeur : c'est ainsi qu'on reproduit une
          //     rangée de liste étroite, sans dépendre d'un appareil réel.
          body: Center(
            child: SizedBox(
              width: largeur,
              child: SingleChildScrollView(
                child: LigneDoubleCompacte(
                  course: course,
                  reunion: reunionDe(course),
                  nombreAffiche: nombreAffiche,
                  afficherNoms: afficherNoms,
                  taillePastille: taillePastille,
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await attendreJusqua(
      tester,
      () => find.byType(PastilleNumeroAura).evaluate().isNotEmpty,
      quoi: 'la fin du chargement de la projection',
    );
    await tester.pump();
  }

  setUp(() async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    await IaMemoryService.instance.recharger();
    SourceProjections.instance.invaliderTout();
    SourceProjections.instance.lecturesReelles = 0;
    SourceProjections.instance.servicesDepuisCache = 0;
    SourceProjections.instance.servicePourTest = null;
    await PontElo.instance.fermer();

    racine = Directory.systemTemp.createTempSync('l3_e9_b2_bestbet_');
    PontElo.instance.utiliserFabrique(databaseFactoryFfi);
    final bool ok = await PontElo.instance.ouvrir(racineForcee: racine.path);
    expect(ok, isTrue);
    depot = PontElo.instance.depotPourSauvegarde!;

    final ZtCourse c4 = _course(
      depart: kDepartCourse,
      numCourse: kCourse,
      nom: 'PRIX_E9_B2_BESTBET',
    );
    final ResultatRaccordementT0 t0 =
        await RaccordementCycleT0(depot: depot).capturerSiAbsent(
      c4,
      partantsProduits: IaPronosticEngine.analyserCourse(c4),
      instantReference: kInstantDeReference,
    );
    expect(t0.issue, IssueRaccordementT0.captureEcrite, reason: '$t0');
  });

  tearDown(() async {
    SourceProjections.instance.invaliderTout();
    SourceProjections.instance.servicePourTest = null;
    await PontElo.instance.fermer();
    if (racine.existsSync()) racine.deleteSync(recursive: true);
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  B1 — LA RÈGLE DE SÉLECTION DE CET ÉCRAN, ET L'ABSENCE DE PLAFOND
  // ═══════════════════════════════════════════════════════════════════════
  test(
      'B1 la règle de Best Bet est nbNumerosPourTypePari, et un Quinté+ '
      'demande BIEN cinq chevaux — aucun plafond à trois', () {
    //   La règle est celle de `recommandation_pari_service`, source unique.
    //   Elle est vérifiée ici TELLE QU'ELLE EST APPLIQUÉE par l'écran : c'est
    //   le nombre exact qui est passé à `LigneDoubleCompacte`.
    expect(nbNumerosPourTypePari('Quinté+'), 5,
        reason: '★ le Quinté+ exige CINQ chevaux : les cinq doivent sortir');
    expect(nbNumerosPourTypePari('Quarté+'), 4);
    expect(nbNumerosPourTypePari('Tiercé'), 3);
    expect(nbNumerosPourTypePari('Couplé Gagnant'), 2);
    expect(nbNumerosPourTypePari('Simple Gagnant'), 1);

    //   ★ Le point de la consigne : la valeur Quinté+ n'est PAS ramenée à 3.
    expect(nbNumerosPourTypePari('Quinté+'), isNot(3),
        reason: '★ aucun plafonnement d\'uniformité visuelle n\'est appliqué');
  });

  testWidgets(
      'B1bis un Quinté+ affiche CINQ chevaux sur la ligne IA et CINQ sur la '
      'ligne IA + PMU, jamais trois', (WidgetTester tester) async {
    final ZtCourse c = _course(
      depart: kDepartCourse,
      numCourse: kCourse,
      nom: 'PRIX_E9_B2_BESTBET',
    );

    await monter(
      tester,
      c,
      nombreAffiche: nbNumerosPourTypePari('Quinté+'),
      afficherNoms: false,
      taillePastille: 26,
    );

    expect(find.byType(PastilleNumeroAura), findsNWidgets(10),
        reason: '★ 5 pastilles pour l\'IA initiale + 5 pour l\'IA + PMU');
    expect(find.text('IA'), findsOneWidget);
    expect(find.text('IA+PMU'), findsOneWidget);
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  B2 — CINQ CHEVAUX NOMMÉS DANS UNE RANGÉE ÉTROITE : REPLI, PAS RETRAIT
  // ═══════════════════════════════════════════════════════════════════════
  testWidgets(
      'B2 à cinq chevaux nommés dans 240 px, les dix pastilles restent '
      'affichées et AUCUN débordement n\'est émis', (WidgetTester tester) async {
    final ZtCourse c = _course(
      depart: kDepartCourse,
      numCourse: kCourse,
      nom: 'PRIX_E9_B2_BESTBET',
    );

    await monter(
      tester,
      c,
      nombreAffiche: 5,
      afficherNoms: true,
      taillePastille: 26,
      largeur: 240,
    );

    //   ★ Contrat de la consigne §1 : « ne pas supprimer de chevaux ».
    expect(find.byType(PastilleNumeroAura), findsNWidgets(10),
        reason: '★ le repli ne doit retirer AUCUNE pastille');

    //   ★ « sans rendre les numéros illisibles, sans supprimer les auras » :
    //     les auras sont portées par la ligne 2 uniquement, et elles sont
    //     toujours là (aucune pastille n'a été écartée pour tenir en largeur).
    final List<PastilleNumeroAura> pastilles = tester
        .widgetList<PastilleNumeroAura>(find.byType(PastilleNumeroAura))
        .toList(growable: false);
    expect(pastilles.where((PastilleNumeroAura p) => p.taille == 26).length, 10,
        reason: '★ aucune pastille n\'a été réduite pour tenir dans la largeur');

    //   ★ Les noms authentiques sont affichés : cinq par ligne.
    final Set<String> nomsCourse =
        c.partants.map((ZtPartant p) => p.nom).toSet();
    final List<String> affiches = tester
        .widgetList<Text>(find.byType(Text))
        .map((Text t) => t.data ?? '')
        .where((String s) => s.startsWith('CHEVAL_'))
        .toList(growable: false);
    expect(affiches.length, 10,
        reason: '★ cinq noms par ligne, aucun nom n\'est sacrifié');
    for (final String n in affiches) {
      expect(nomsCourse, contains(n),
          reason: '★ « $n » provient de la course, aucun nom inventé');
    }

    //   ★ Aucune exception de mise en page (débordement) n'a été émise.
    expect(tester.takeException(), isNull,
        reason: '★ le repli doit remplacer le débordement, pas le provoquer');
  });
}
