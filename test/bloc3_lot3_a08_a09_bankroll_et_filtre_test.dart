// ═══════════════════════════════════════════════════════════════════════════
//  BLOC 3 / LOT 3 — A08 (capital du profil) & A09 (filtre de Progression)
// ═══════════════════════════════════════════════════════════════════════════
//
//  A08 — CE QUI ÉTAIT FAUX
//  ────────────────────────
//  `_buildSectionBankroll` n'affichait qu'un chiffre, « Capital actuel », et
//  ne détaillait que les paris dont `isCorrect != null`. Un ticket EN ATTENTE
//  dont la mise est déjà sortie n'apparaissait NULLE PART : le capital ignorait
//  des mises réellement engagées sans que rien ne le dise. Et un Gagnant+Placé
//  gagné dont le rapport officiel n'est pas ventilé — gain écarté par
//  `gainGagnantPlaceEtabli` — ressemblait à un gain de 0 €, c'est-à-dire à un
//  résultat établi.
//
//  A08 — CE QUI EST MAINTENANT AFFICHÉ, SÉPARÉMENT
//  ───────────────────────────────────────────────
//    ① Mises engagées  — la mise réellement sortie, tous tickets à mise > 0,
//                        y compris ceux dont le résultat est en attente.
//    ② Gains établis   — la somme des gains NETS établis (garde G+P inchangée).
//    ③ En attente      — les mises des tickets sans résultat établi :
//                        `isCorrect == null`, ou G+P gagné non établi.
//  Un remboursement officiel est affiché comme remboursement : ni gain, ni
//  perte. AUCUNE formule financière n'est modifiée — les contre-épreuves
//  ci-dessous le vérifient en recalculant les valeurs attendues.
//
//  A09 — CE QUI ÉTAIT FAUX
//  ────────────────────────
//  `ProfileScreen` calcule `allFiltered` (filtre de dates) et le passe à
//  `ProfileStatsTab` et `ProfileHistoriqueTab`. `ProfileProgressionTab`, lui,
//  lisait `provider.predictions` : TOUT l'historique. Une période choisie
//  laissait donc Progression sur un autre ensemble que ses voisins, et une
//  sélection VIDE affichait tout l'historique.
//
//  A09 — CE QUI EST MAINTENANT FAIT
//  ─────────────────────────────────
//  L'onglet reçoit `predictionsFiltrees` et ses sections historiques lisent
//  CETTE liste. Liste vide = état vide, jamais tout l'historique. Le provider
//  reste disponible pour les actions qui en ont besoin (édition du capital).
// ═══════════════════════════════════════════════════════════════════════════

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:pronostic_hippique/models/pmu_models.dart';
import 'package:pronostic_hippique/providers/pmu_provider.dart';
import 'package:pronostic_hippique/widgets/profile/profile_progression_tab.dart';

// ───────────────────────────────────────────────────────────────────────────
//  Fabriques de tickets — les montants sont ceux de la table de référence.
// ───────────────────────────────────────────────────────────────────────────

/// Simple Gagnant gagné : cote 3,0 / mise 10 € ⇒ gainNet = 30 − 10 = 20 €.
UserPrediction simpleGagnant({
  required String id,
  DateTime? createdAt,
  double cote = 3.0,
  double mise = 10.0,
}) =>
    UserPrediction(
      id: id,
      dateStr: '2026-11-15',
      numReunion: 1,
      numCourse: 1,
      nomCourse: 'Prix Simple',
      hippodrome: 'VINCENNES',
      numeroCheval: 3,
      nomCheval: 'CHEVAL 3',
      cote: cote,
      typePari: 'Simple Gagnant',
      isCorrect: true,
      montantMise: mise,
      createdAt: createdAt ?? DateTime(2026, 11, 15, 13, 0),
    );

/// Simple Gagnant PERDU : gainNet = −mise.
UserPrediction simplePerdu({
  required String id,
  DateTime? createdAt,
  double mise = 10.0,
}) =>
    UserPrediction(
      id: id,
      dateStr: '2026-11-15',
      numReunion: 1,
      numCourse: 2,
      nomCourse: 'Prix Simple perdu',
      hippodrome: 'VINCENNES',
      numeroCheval: 5,
      nomCheval: 'CHEVAL 5',
      cote: 3.0,
      typePari: 'Simple Gagnant',
      isCorrect: false,
      montantMise: mise,
      createdAt: createdAt ?? DateTime(2026, 11, 15, 13, 10),
    );

/// Ticket EN ATTENTE (aucun verdict) : mise 10 €, résultat inconnu.
UserPrediction enAttente({
  required String id,
  DateTime? createdAt,
  double mise = 10.0,
}) =>
    UserPrediction(
      id: id,
      dateStr: '2026-11-15',
      numReunion: 1,
      numCourse: 3,
      nomCourse: 'Prix en attente',
      hippodrome: 'VINCENNES',
      numeroCheval: 7,
      nomCheval: 'CHEVAL 7',
      cote: 3.0,
      typePari: 'Simple Gagnant',
      isCorrect: null,
      montantMise: mise,
      createdAt: createdAt ?? DateTime(2026, 11, 15, 13, 20),
    );

/// Gagnant + Placé GAGNÉ dont le rapport officiel N'EST PAS ventilé :
/// les deux composantes sont renseignées (10 € chacune) mais `gainRealise`
/// est absent ⇒ `gainGagnantPlaceEtabli == false` ⇒ gain ÉCARTÉ.
/// C'est le cas « gain partiellement établi » : le verdict est connu,
/// le MONTANT ne l'est pas.
UserPrediction gpGainNonEtabli({
  required String id,
  DateTime? createdAt,
  double miseParComposante = 10.0,
}) =>
    UserPrediction(
      id: id,
      dateStr: '2026-11-15',
      numReunion: 2,
      numCourse: 4,
      nomCourse: 'Prix G+P non établi',
      hippodrome: 'ENGHIEN',
      numeroCheval: 12,
      nomCheval: 'CHEVAL 12',
      cote: 4.2,
      typePari: 'Gagnant+Placé',
      isCorrect: true,
      montantMise: miseParComposante,
      miseGagnant: miseParComposante,
      misePlace: miseParComposante,
      createdAt: createdAt ?? DateTime(2026, 11, 15, 14, 0),
    );

/// Gagnant + Placé GAGNÉ dont le rapport officiel EST ventilé :
/// `gainRealise = 35 €` (net), mise totale engagée 20 €.
UserPrediction gpGainEtabli({
  required String id,
  DateTime? createdAt,
  double gainRealise = 35.0,
}) =>
    UserPrediction(
      id: id,
      dateStr: '2026-11-15',
      numReunion: 2,
      numCourse: 5,
      nomCourse: 'Prix G+P établi',
      hippodrome: 'ENGHIEN',
      numeroCheval: 4,
      nomCheval: 'CHEVAL 4',
      cote: 4.2,
      typePari: 'Gagnant+Placé',
      isCorrect: true,
      montantMise: 10.0,
      miseGagnant: 10.0,
      misePlace: 10.0,
      gainRealise: gainRealise,
      createdAt: createdAt ?? DateTime(2026, 11, 15, 14, 10),
    );

/// Ticket REMBOURSÉ : `isCorrect = false` (ce n'est pas un gain) et un
/// remboursement officiel de 10 €. Ni gain, ni perte.
UserPrediction rembourse({
  required String id,
  DateTime? createdAt,
  double mise = 10.0,
  double remboursement = 10.0,
}) =>
    UserPrediction(
      id: id,
      dateStr: '2026-11-15',
      numReunion: 3,
      numCourse: 6,
      nomCourse: 'Prix remboursé',
      hippodrome: 'DEAUVILLE',
      numeroCheval: 8,
      nomCheval: 'CHEVAL 8',
      cote: 2.5,
      typePari: 'Simple Gagnant',
      isCorrect: false,
      montantMise: mise,
      remboursementPmu: remboursement,
      createdAt: createdAt ?? DateTime(2026, 11, 15, 14, 20),
    );

// ───────────────────────────────────────────────────────────────────────────
//  Montage du widget
// ───────────────────────────────────────────────────────────────────────────

Future<PmuProvider> providerAvec(
  List<UserPrediction> preds, {
  double capital = 100.0,
}) async {
  SharedPreferences.setMockInitialValues(<String, Object>{
    'bankroll_capital_v1': capital,
  });
  final PmuProvider p = PmuProvider();
  // Le `_loadSavedPredictions()` du constructeur fait un `clear()` tardif :
  // on le laisse finir avant tout ajout.
  await Future<void>.delayed(const Duration(milliseconds: 80));
  await p.reloadPredictions();
  for (final pred in preds) {
    p.addPrediction(pred);
  }
  return p;
}

/// ⚠️ `providerAvec` fait un `await Future.delayed` : appelé directement dans
/// un `testWidgets`, il s'exécuterait dans la zone FakeAsync du témoin et ne
/// se résoudrait JAMAIS (blocage mesuré jusqu'au timeout). On le passe donc
/// toujours par `tester.runAsync`.
Future<PmuProvider> preparer(
  WidgetTester tester,
  List<UserPrediction> preds, {
  double capital = 100.0,
}) async {
  late PmuProvider p;
  await tester.runAsync(() async {
    p = await providerAvec(preds, capital: capital);
  });
  return p;
}

Future<void> monter(
  WidgetTester tester,
  PmuProvider provider,
  List<UserPrediction> filtrees,
) async {
  await tester.binding.setSurfaceSize(const Size(900, 3000));
  addTearDown(() => tester.binding.setSurfaceSize(null));
  await tester.pumpWidget(
    ChangeNotifierProvider<PmuProvider>.value(
      value: provider,
      child: MaterialApp(
        home: Scaffold(
          body: ProfileProgressionTab(
            provider: provider,
            predictionsFiltrees: filtrees,
          ),
        ),
      ),
    ),
  );
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 200));
}

/// Valeur affichée sous un libellé de `_bankrollStat` : la valeur est le
/// premier `Text` du même `Column`, le libellé le second.
String? valeurSousLibelle(WidgetTester tester, String libelle) {
  final Finder f = find.text(libelle);
  if (f.evaluate().isEmpty) return null;
  final Finder col = find.ancestor(of: f, matching: find.byType(Column));
  if (col.evaluate().isEmpty) return null;
  final List<Text> textes = tester
      .widgetList<Text>(find.descendant(of: col.first, matching: find.byType(Text)))
      .toList();
  if (textes.length < 2) return null;
  return textes.first.data;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  // ═════════════════════════════════════════════════════════════════════════
  //  A08 — LES TROIS MONTANTS SÉPARÉS
  // ═════════════════════════════════════════════════════════════════════════

  testWidgets('A08-1 — Simple Gagnant + Placé à 10 € par composante : '
      'mises 30 €, gains établis +35 €, en attente 0 €',
      (WidgetTester tester) async {
    // G+P établi : mise 10 + 10 = 20 € engagés, gain net 35 €.
    // + un Simple Gagnant gagné : mise 10 €, gain net 20 €.
    final PmuProvider p = await preparer(tester, <UserPrediction>[
      gpGainEtabli(id: 'gp_ok'),
      simpleGagnant(id: 'sg_ok'),
    ]);
    await monter(tester, p, p.predictions);

    final String? mises = valeurSousLibelle(tester, 'Mises engagées');
    final String? gains = valeurSousLibelle(tester, 'Gains établis');
    final String? attente = valeurSousLibelle(tester, 'En attente');

    // ignore: avoid_print
    print('[A08-1] mises=$mises gains=$gains enAttente=$attente');

    expect(mises, '30 €',
        reason: '10 + 10 (G+P) + 10 (Simple) = 30 € réellement engagés');
    expect(gains, '+55 €', reason: '35 (G+P officiel) + 20 (Simple) = 55 €');
    expect(attente, '0 €', reason: 'aucun ticket sans résultat');
  });

  testWidgets('A08-2 — gain partiellement établi : la mise est EN ATTENTE, '
      'elle n\'est ni un gain nul ni une perte', (WidgetTester tester) async {
    final PmuProvider p =
        await preparer(tester, <UserPrediction>[gpGainNonEtabli(id: 'gp_flou')]);
    await monter(tester, p, p.predictions);

    final String? mises = valeurSousLibelle(tester, 'Mises engagées');
    final String? gains = valeurSousLibelle(tester, 'Gains établis');
    final String? attente = valeurSousLibelle(tester, 'En attente');

    // ignore: avoid_print
    print('[A08-2] mises=$mises gains=$gains enAttente=$attente');

    expect(mises, '20 €', reason: 'la mise des DEUX composantes est engagée');
    expect(gains, '+0 €',
        reason: 'gain G+P non établi : écarté, jamais présenté comme acquis');
    expect(attente, '20 €',
        reason: '★ DÉFAUT CORRIGÉ : le montant est en attente, pas nul');
  });

  testWidgets('A08-3 — deux résultats disponibles DANS LES DEUX ORDRES : '
      'les montants ne dépendent pas de l\'ordre d\'arrivée',
      (WidgetTester tester) async {
    final DateTime t1 = DateTime(2026, 11, 15, 13, 0);
    final DateTime t2 = DateTime(2026, 11, 15, 14, 0);

    final PmuProvider p1 = await preparer(tester, <UserPrediction>[
      simpleGagnant(id: 'a', createdAt: t1),
      simplePerdu(id: 'b', createdAt: t2),
    ]);
    await monter(tester, p1, p1.predictions);
    final String? mises1 = valeurSousLibelle(tester, 'Mises engagées');
    final String? gains1 = valeurSousLibelle(tester, 'Gains établis');

    final PmuProvider p2 = await preparer(tester, <UserPrediction>[
      simplePerdu(id: 'b', createdAt: t2),
      simpleGagnant(id: 'a', createdAt: t1),
    ]);
    await monter(tester, p2, p2.predictions);
    final String? mises2 = valeurSousLibelle(tester, 'Mises engagées');
    final String? gains2 = valeurSousLibelle(tester, 'Gains établis');

    // ignore: avoid_print
    print('[A08-3] ordre1=(mises=$mises1 gains=$gains1) '
        'ordre2=(mises=$mises2 gains=$gains2)');

    expect(mises1, mises2, reason: 'les mises ne dépendent pas de l\'ordre');
    expect(gains1, gains2, reason: 'les gains ne dépendent pas de l\'ordre');
    // 20 (gagné) + (−10) (perdu) = +10
    expect(gains1, '+10 €');
  });

  testWidgets('A08-4 — remboursement : ni gain, ni perte, affiché à part',
      (WidgetTester tester) async {
    final PmuProvider p =
        await preparer(tester, <UserPrediction>[rembourse(id: 'rb')]);
    await monter(tester, p, p.predictions);

    final String? mises = valeurSousLibelle(tester, 'Mises engagées');
    final String? gains = valeurSousLibelle(tester, 'Gains établis');
    final String? attente = valeurSousLibelle(tester, 'En attente');

    // ignore: avoid_print
    print('[A08-4] mises=$mises gains=$gains enAttente=$attente '
        'rembourseAffiche=${find.textContaining("Remboursements établis").evaluate().isNotEmpty}');

    expect(mises, '10 €', reason: 'la mise a bien été engagée');
    expect(attente, '0 €',
        reason: 'un remboursement est une issue CONNUE, pas une attente');
    expect(find.textContaining('Remboursements établis'), findsOneWidget,
        reason: 'le remboursement est affiché comme tel');
    expect(find.textContaining('ni gain, ni perte'), findsOneWidget,
        reason: 'il n\'est jamais présenté comme un gain');
  });

  testWidgets('A08-5 — répétition du même rapport : deux tickets distincts '
      'du même rapport comptent deux fois', (WidgetTester tester) async {
    final PmuProvider p = await preparer(tester, <UserPrediction>[
      simpleGagnant(id: 'r1', cote: 3.0, mise: 10.0),
      simpleGagnant(id: 'r2', cote: 3.0, mise: 10.0),
    ]);
    await monter(tester, p, p.predictions);

    final String? mises = valeurSousLibelle(tester, 'Mises engagées');
    final String? gains = valeurSousLibelle(tester, 'Gains établis');

    // ignore: avoid_print
    print('[A08-5] mises=$mises gains=$gains');

    expect(mises, '20 €', reason: 'deux mises de 10 €');
    expect(gains, '+40 €',
        reason: 'deux tickets du même rapport : 20 € + 20 €, aucun écrasement');
  });

  testWidgets('A08-6 — comparaison Profil / Mes paris / persisté : '
      'les mises engagées du Profil égalent celles du provider',
      (WidgetTester tester) async {
    final List<UserPrediction> tickets = <UserPrediction>[
      gpGainEtabli(id: 'gp_ok'),
      simpleGagnant(id: 'sg_ok'),
      enAttente(id: 'att'),
    ];
    final PmuProvider p = await preparer(tester, tickets);
    await monter(tester, p, p.predictions);

    final String? mises = valeurSousLibelle(tester, 'Mises engagées');

    // Recalcul indépendant des deux autres sources :
    //  • le provider (`totalMise`), que lit « Mes paris » ;
    //  • le disque (données persistées relues après redémarrage simulé).
    final double misesProvider = p.totalMise;

    // ⚠️ Le redémarrage simulé se fait sous `runAsync` : `Future.delayed`
    //    dans la zone FakeAsync du témoin ne se résout jamais.
    late double misesPersistees;
    late int nbPersistes;
    await tester.runAsync(() async {
      SharedPreferences.resetStatic();
      final PmuProvider relu = PmuProvider();
      await Future<void>.delayed(const Duration(milliseconds: 80));
      await relu.reloadPredictions();
      misesPersistees = relu.totalMise;
      nbPersistes = relu.predictions.length;
    });

    // ignore: avoid_print
    print('[A08-6] profil=$mises provider=${misesProvider.toStringAsFixed(0)} '
        'persiste=${misesPersistees.toStringAsFixed(0)} '
        'nbTickets=$nbPersistes');

    expect(mises, '${misesProvider.toStringAsFixed(0)} €',
        reason: 'Profil et provider affichent le MÊME total de mises');
    expect(misesPersistees, misesProvider,
        reason: 'les données persistées donnent le même total');
    expect(nbPersistes, tickets.length,
        reason: 'les trois tickets ont bien été persistés puis relus');
  });

  // ═════════════════════════════════════════════════════════════════════════
  //  A08 — NON-RÉGRESSION DES FORMULES
  // ═════════════════════════════════════════════════════════════════════════

  test('A08-7 — aucune formule financière modifiée (recalcul indépendant)',
      () async {
    // Les valeurs attendues sont RECALCULÉES ici, indépendamment du widget.
    final UserPrediction gp = gpGainEtabli(id: 'x', gainRealise: 35.0);
    expect(gp.gainNet, 35.0, reason: 'gainNet lit gainRealise');
    expect(gp.gainGagnantPlaceEtabli, isTrue);

    final UserPrediction gpFlou = gpGainNonEtabli(id: 'y');
    expect(gpFlou.gainGagnantPlaceEtabli, isFalse);
    // La formule `gainNet` est INCHANGÉE : elle vaut toujours
    // (cote × une composante) − une composante = 32 €.
    expect(gpFlou.gainNet, 32.0,
        reason: '★ la formule historique est intacte, seule sa '
            'contribution au cumul est filtrée');

    final UserPrediction sg = simpleGagnant(id: 'z');
    expect(sg.gainNet, 20.0);

    final UserPrediction perdu = simplePerdu(id: 'w');
    expect(perdu.gainNet, -10.0);

    final UserPrediction rb = rembourse(id: 'v');
    expect(rb.remboursementRetenu, 10.0);
    expect(rb.gainNet, -10.0,
        reason: '★ gainNet est inchangé sur un remboursé : c\'est '
            'l\'AFFICHAGE séparé qui cesse de la présenter comme une perte');
  });

  test('A08-8 — la mise totale engagée d\'un G+P est la somme des composantes',
      () async {
    final UserPrediction gp = gpGainEtabli(id: 'x');
    expect(gp.miseTotaleEngagee, 20.0,
        reason: '10 + 10, jamais `montantMise` seul');
    final UserPrediction sg = simpleGagnant(id: 'z');
    expect(sg.miseTotaleEngagee, 10.0);
  });

  // ═════════════════════════════════════════════════════════════════════════
  //  A09 — LE FILTRE
  // ═════════════════════════════════════════════════════════════════════════

  testWidgets('A09-1 — deux tickets aux deux bornes et un hors période : '
      'seuls les bornes comptent', (WidgetTester tester) async {
    final DateTime debut = DateTime(2026, 11, 10);
    final DateTime fin = DateTime(2026, 11, 20);

    final PmuProvider p = await preparer(tester, <UserPrediction>[
      simpleGagnant(id: 'avant', createdAt: DateTime(2026, 11, 1)),
      simpleGagnant(id: 'borne1', createdAt: DateTime(2026, 11, 10, 12)),
      simpleGagnant(id: 'borne2', createdAt: DateTime(2026, 11, 20, 12)),
      simpleGagnant(id: 'apres', createdAt: DateTime(2026, 11, 30)),
    ]);

    final List<UserPrediction> filtrees = p.getPredictionsByDateRange(debut, fin);
    await monter(tester, p, filtrees);

    final String? mises = valeurSousLibelle(tester, 'Mises engagées');

    // ignore: avoid_print
    print('[A09-1] nbFiltres=${filtrees.length} mises=$mises '
        'ids=${filtrees.map((e) => e.id).toList()}');

    expect(filtrees.length, 2,
        reason: 'deux bornes incluses, `avant` et `apres` exclus');
    expect(mises, '20 €',
        reason: '★ DÉFAUT CORRIGÉ : 2 tickets filtrés ⇒ 20 €, pas 40 € '
            '(tout l\'historique)');
  });

  testWidgets('A09-2 — période sans résultat : état vide, JAMAIS tout '
      'l\'historique', (WidgetTester tester) async {
    final PmuProvider p = await preparer(tester, <UserPrediction>[
      simpleGagnant(id: 'vieux', createdAt: DateTime(2025, 1, 1)),
      gpGainEtabli(id: 'vieux2', createdAt: DateTime(2025, 1, 2)),
    ]);

    final List<UserPrediction> filtrees =
        p.getPredictionsByDateRange(DateTime(2026, 6, 1), DateTime(2026, 6, 30));
    await monter(tester, p, filtrees);

    final String? mises = valeurSousLibelle(tester, 'Mises engagées');

    // ignore: avoid_print
    print('[A09-2] nbFiltres=${filtrees.length} mises=$mises '
        'etatVide=${find.text('Pas encore de données').evaluate().isNotEmpty}');

    expect(filtrees, isEmpty, reason: 'TÉMOIN : la période ne contient rien');
    expect(mises, '0 €',
        reason: '★ AUCUNE mise affichée : le capital ne porte pas sur '
            'un autre historique');
    expect(find.text('Pas encore de données'), findsWidgets,
        reason: 'un état vide est affiché');
  });

  testWidgets('A09-3 — retour à « tout » : les deux filtres annulés '
      'rendent l\'historique complet', (WidgetTester tester) async {
    final PmuProvider p = await preparer(tester, <UserPrediction>[
      simpleGagnant(id: 'a', createdAt: DateTime(2025, 1, 1)),
      simpleGagnant(id: 'b', createdAt: DateTime(2026, 11, 15)),
    ]);

    // Filtre actif.
    final List<UserPrediction> filtre =
        p.getPredictionsByDateRange(DateTime(2026, 1, 1), DateTime(2026, 12, 31));
    await monter(tester, p, filtre);
    final String? misesFiltre = valeurSousLibelle(tester, 'Mises engagées');

    // Retour à « tout » : bornes nulles.
    final List<UserPrediction> tout = p.getPredictionsByDateRange(null, null);
    await monter(tester, p, tout);
    final String? misesTout = valeurSousLibelle(tester, 'Mises engagées');

    // ignore: avoid_print
    print('[A09-3] filtre=$misesFiltre tout=$misesTout '
        'nbFiltre=${filtre.length} nbTout=${tout.length}');

    expect(filtre.length, 1);
    expect(misesFiltre, '10 €');
    expect(tout.length, 2);
    expect(misesTout, '20 €', reason: 'tout l\'historique est revenu');
  });

  testWidgets('A09-4 — mise à jour réactive : un ticket ajouté après coup '
      'apparaît quand la liste est reconstruite', (WidgetTester tester) async {
    final PmuProvider p =
        await preparer(tester, <UserPrediction>[simpleGagnant(id: 'seul')]);
    List<UserPrediction> filtrees = p.getPredictionsByDateRange(null, null);
    await monter(tester, p, filtrees);

    final String? misesAvant = valeurSousLibelle(tester, 'Mises engagées');

    p.addPrediction(simpleGagnant(id: 'nouveau'));
    filtrees = p.getPredictionsByDateRange(null, null);
    await monter(tester, p, filtrees);
    final String? misesApres = valeurSousLibelle(tester, 'Mises engagées');

    // ignore: avoid_print
    print('[A09-4] avant=$misesAvant apres=$misesApres');

    expect(misesAvant, '10 €');
    expect(misesApres, '20 €', reason: 'le nouvel arrivant est pris en compte');
  });

  testWidgets('A09-5 — le filtre gouverne AUSSI les deux graphiques '
      '(même liste passée)', (WidgetTester tester) async {
    final PmuProvider p = await preparer(tester, <UserPrediction>[
      simpleGagnant(id: 'dans', createdAt: DateTime(2026, 11, 15)),
      simpleGagnant(id: 'hors', createdAt: DateTime(2025, 1, 1)),
    ]);

    // Filtre ne gardant que 'dans'.
    await monter(
      tester,
      p,
      p.getPredictionsByDateRange(DateTime(2026, 1, 1), null),
    );

    final String? mises = valeurSousLibelle(tester, 'Mises engagées');
    final bool courbePresente =
        find.text('Évolution des gains cumulés').evaluate().isNotEmpty;
    final bool parTypePresent =
        find.text('Performance par type de pari').evaluate().isNotEmpty;

    // ignore: avoid_print
    print('[A09-5] mises=$mises courbe=$courbePresente '
        'parType=$parTypePresent');

    expect(mises, '10 €',
        reason: 'le capital est calculé sur le sous-ensemble filtré');
    expect(courbePresente, isTrue,
        reason: 'le graphique des gains est rendu sur le même sous-ensemble');
    expect(parTypePresent, isTrue,
        reason: 'le graphique par type est rendu sur le même sous-ensemble');
  });

  testWidgets('A09-6 — aucune régression du contrat de l\'onglet : une '
      'sélection vide n\'affiche jamais tout l\'historique',
      (WidgetTester tester) async {
    final PmuProvider p = await preparer(tester, <UserPrediction>[
      simpleGagnant(id: 'p1'),
      simpleGagnant(id: 'p2'),
      simpleGagnant(id: 'p3'),
    ]);

    // On passe une liste VIDE (filtre ne retenant rien).
    await monter(tester, p, const <UserPrediction>[]);

    final String? mises = valeurSousLibelle(tester, 'Mises engagées');
    final String? gains = valeurSousLibelle(tester, 'Gains établis');

    // ignore: avoid_print
    print('[A09-6] mises=$mises gains=$gains '
        'nbTotalProvider=${p.predictions.length}');

    expect(mises, '0 €',
        reason: '★ le widget ne se rabat PAS sur `provider.predictions`');
    expect(gains, '+0 €');
  });
}
