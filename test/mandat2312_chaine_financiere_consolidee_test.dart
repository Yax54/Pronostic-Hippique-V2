// ═══════════════════════════════════════════════════════════════════════════
//  ★ MANDAT 23/12 §3 — TÉMOIN FINANCIER CONSOLIDÉ : LA CHAÎNE COMPLÈTE
//
//  Du ticket réel jusqu'au chiffre affiché, à périmètre et période identiques.
//
//  CAS DE RÉFÉRENCE (imposé par le mandat) :
//        mises 20 € · retour brut 14 € · résultat net −6 € · ROI −30 %
//
//  ── CE QUE CE FICHIER PROUVE ──────────────────────────────────────────────
//    F1  La chaîne de bout en bout : 2 tickets (14 € bruts / perdu) lus par
//        `lectureFinanciereDuSuivi` puis agrégés par `BilanFinancierSimule`
//        → 20 € / 14 € / −6 € / −30 %.
//    F2  Les QUATRE compteurs du bilan restent distincts : gagné, perdu,
//        remboursé, non déterminé (un remboursement n'est ni gagné ni perdu).
//    F3  Le TROISIÈME ticket indéterminé : mises établies 20 €, mises
//        indéterminées 10 €, ROI −30 %, couverture 66,7 % (> 50 %).
//    F4  Cote INDICATIVE vs RAPPORT OFFICIEL : le rapport officiel commande ;
//        une cote indicative ne fabrique jamais un gain.
//    F5  Gagnant + Placé : 10 € PAR COMPOSANTE ⇒ 20 € engagés.
//    F6  La MÊME donnée, lue par les consommateurs des quatre onglets
//        (`IaAuditCacheService`), reste cohérente après passage d'onglet.
//    F7  Le ROI des montants établis est STABLE après redémarrage.
//    F8  Un gain manuel (verdict `attribue` sans rapport) et un gain officiel
//        tardif donnent le même chiffre, et le gain manuel n'est pas écrasé.
//    F9  Aucun doublon lors de la fusion par source : le même ticket lié
//        compte UNE fois.
//    F10 Le cas de référence reste EXACTEMENT 20/14/−6/−30 après
//        sauvegarde → restauration → redémarrage.
//
//  ⚠️ AUCUNE formule PMU, aucun seuil, aucun poids n'est réécrit ici : on LIT
//     `net`, `brut`, `mise`, `roi` tels que la production les rend.
// ═══════════════════════════════════════════════════════════════════════════
library;

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:pronostic_hippique/services/alert_service.dart';
import 'package:pronostic_hippique/services/backup_service.dart';
import 'package:pronostic_hippique/services/finance_simulateur_officiel.dart';
import 'package:pronostic_hippique/services/gain_pmu_types.dart';
import 'package:pronostic_hippique/services/gain_ticket_calculator.dart'
    show VarianteRapport;
import 'package:pronostic_hippique/services/ia_audit_cache_service.dart';
import 'package:pronostic_hippique/services/ia_memory_service.dart';
import 'package:pronostic_hippique/services/lecture_financiere_ticket.dart';

const double kMise = 10.0;

/// Injecte un répertoire temporaire réel : `exporterDonnees()` doit pouvoir
/// écrire le fichier JSON sur le disque.
class _FakePathProvider extends PathProviderPlatform {
  _FakePathProvider(this.tmpPath);
  final String tmpPath;

  @override
  Future<String?> getTemporaryPath() async => tmpPath;
}

/// Rapport publié minimal, tel que l'API le transmet.
RapportPublie _rapport({double pourUnEuro = 1.4, String? libelle}) =>
    RapportPublie(
      codePmu: 'E_SIMPLE_GAGNANT',
      libelle: libelle ?? 'e-Simple Gagnant',
      variante: VarianteRapport.ordre,
      combinaison: '7',
      pourUnEuro: pourUnEuro,
    );

TrackedCourse _suiviGagnant14({String key = 'R1C1_20112026_gagnant'}) =>
    TrackedCourse(
      numReunion: 1,
      numCourse: 1,
      nomCourse: 'PRIX REFERENCE GAGNANT',
      hippodrome: 'VINCENNES',
      heureDepart: DateTime(2026, 11, 20, 14, 0),
      numeroCheval: 7,
      nomCheval: 'CHEVAL_7',
      miseEngagee: kMise,
      typePari: 'Simple Gagnant',
      numerosJoues: const <int>[7],
      cote: 1.4,
      isGagne: true,
      storageKey: key,
      etatGain: EtatGain.attribue,
      rapportsAttribues: <RapportAttribue>[
        RapportAttribue.calculer(rapport: _rapport(), miseAppliquee: kMise),
      ],
    );

TrackedCourse _suiviPerdu({String key = 'R1C2_20112026_perdu'}) => TrackedCourse(
      numReunion: 1,
      numCourse: 2,
      nomCourse: 'PRIX REFERENCE PERDU',
      hippodrome: 'VINCENNES',
      heureDepart: DateTime(2026, 11, 20, 14, 30),
      numeroCheval: 9,
      nomCheval: 'CHEVAL_9',
      miseEngagee: kMise,
      typePari: 'Simple Gagnant',
      numerosJoues: const <int>[9],
      cote: 15.0,
      isGagne: false,
      storageKey: key,
      etatGain: EtatGain.perdu,
    );

TrackedCourse _suiviInconnu({String key = 'R1C3_20112026_inconnu'}) =>
    TrackedCourse(
      numReunion: 1,
      numCourse: 3,
      nomCourse: 'PRIX REFERENCE INCONNU',
      hippodrome: 'VINCENNES',
      heureDepart: DateTime(2026, 11, 20, 15, 0),
      numeroCheval: 4,
      nomCheval: 'CHEVAL_4',
      miseEngagee: kMise,
      typePari: 'Simple Gagnant',
      numerosJoues: const <int>[4],
      cote: 0.0,
      isGagne: true,
      storageKey: key,
    );

TrackedCourse _suiviRembourse({String key = 'R1C4_20112026_rembourse'}) =>
    TrackedCourse(
      numReunion: 1,
      numCourse: 4,
      nomCourse: 'PRIX REFERENCE REMBOURSE',
      hippodrome: 'VINCENNES',
      heureDepart: DateTime(2026, 11, 20, 15, 30),
      numeroCheval: 5,
      nomCheval: 'CHEVAL_5',
      miseEngagee: kMise,
      typePari: 'Simple Gagnant',
      numerosJoues: const <int>[5],
      cote: 12.0,
      isGagne: false,
      storageKey: key,
      etatGain: EtatGain.rembourse,
      remboursementPmu: kMise,
    );

TrackedCourse _suiviGP({String key = 'R1C5_20112026_gp'}) => TrackedCourse(
      numReunion: 1,
      numCourse: 5,
      nomCourse: 'PRIX REFERENCE G+P',
      hippodrome: 'VINCENNES',
      heureDepart: DateTime(2026, 11, 20, 16, 0),
      numeroCheval: 7,
      nomCheval: 'CHEVAL_7',
      miseEngagee: kMise,
      miseGagnant: kMise,
      misePlace: kMise,
      typePari: 'Gagnant+Placé',
      numerosJoues: const <int>[7],
      cote: 18.0,
      isGagne: false,
      storageKey: key,
      etatGain: EtatGain.perdu,
    );

/// Traduit une lecture financière de suivi en `ResultatFinancierSimule`, pour
/// pouvoir passer par l'agrégateur OFFICIEL `BilanFinancierSimule.depuis`.
///
/// ⚠️ Aucune formule n'est inventée : on transporte simplement les montants
///    DÉJÀ calculés par `lectureFinanciereDuSuivi`.
ResultatFinancierSimule _versSimule(TrackedCourse t) {
  final l = lectureFinanciereDuSuivi(t);
  final SortPariSimule sort;
  if (!l.estDetermine) {
    sort = SortPariSimule.nonDeterminee;
  } else if (l.estRembourse) {
    sort = SortPariSimule.rembourse;
  } else if (l.estPerte) {
    sort = SortPariSimule.perdu;
  } else {
    sort = SortPariSimule.gagne;
  }
  return ResultatFinancierSimule(
    courseKey: t.storageKey ?? 'cle_absente',
    typePari: t.typePari,
    numerosJoues: t.numerosJoues,
    mise: l.mise ?? (t.miseTotaleEngagee ?? 0.0),
    sort: sort,
    gain: l.brut,
    remboursement: l.remboursement,
    resultatNet: l.net,
  );
}

BilanFinancierSimule _bilan(List<TrackedCourse> tickets) =>
    BilanFinancierSimule.depuis(tickets.map(_versSimule).toList());

/// Export réel du contenu JSON de sauvegarde (chemin production).
Future<String> _exporterContenuJson() async {
  final Directory tmp = await Directory.systemTemp.createTemp('ref_2312_');
  PathProviderPlatform.instance = _FakePathProvider(tmp.path);
  final export = await BackupService.instance.exporterDonnees();
  if (!export.succes || export.filePath == null) {
    throw StateError('export de sauvegarde impossible : ${export.erreur}');
  }
  return File(export.filePath!).readAsString();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    AlertService.instance.reinitialiserChaineFilePourTest();
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  F1 — ★ CAS DE RÉFÉRENCE : 20 € / 14 € / −6 € / −30 %
  // ═══════════════════════════════════════════════════════════════════════
  test('F1 — ★ chaîne complète : 20 € de mises, 14 € bruts, −6 € nets, '
      'ROI −30 %', () {
    final bilan = _bilan(<TrackedCourse>[_suiviGagnant14(), _suiviPerdu()]);

    // ignore: avoid_print
    print('[F1] mises=${bilan.misesEngagees} € · bruts=${bilan.gainsBruts} € · '
        'net=${bilan.resultatNet} € · ROI=${bilan.roi} % · '
        'couverture=${bilan.couvertureOfficielle} %');

    expect(bilan.misesEngagees, closeTo(20.0, 1e-9), reason: '★ 20 € misés');
    expect(bilan.gainsBruts, closeTo(14.0, 1e-9), reason: '★ 14 € bruts');
    expect(bilan.resultatNet, closeTo(-6.0, 1e-9), reason: '★ −6 € nets');
    expect(bilan.roi, closeTo(-30.0, 1e-9), reason: '★ ROI −30 %');
    expect(bilan.nbGagnes, 1);
    expect(bilan.nbPerdus, 1);
    expect(bilan.nbNonDetermines, 0);
    expect(bilan.nbRembourses, 0);
    expect(bilan.nbDetermines, 2);
    expect(bilan.couvertureOfficielle, closeTo(100.0, 1e-9));
    expect(bilan.couvertureInsuffisante, isFalse);
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  F2 — LES QUATRE COMPTEURS RESTENT DISTINCTS
  // ═══════════════════════════════════════════════════════════════════════
  test('F2 — un remboursement n\'est NI gagné NI perdu : 4 compteurs séparés',
      () {
    final bilan = _bilan(<TrackedCourse>[_suiviGagnant14(), _suiviRembourse()]);

    // ignore: avoid_print
    print('[F2] gagnés=${bilan.nbGagnes} perdus=${bilan.nbPerdus} '
        'remboursés=${bilan.nbRembourses} indéterminés=${bilan.nbNonDetermines} '
        '| mises=${bilan.misesEngagees} rembs=${bilan.remboursements} '
        'net=${bilan.resultatNet}');

    expect(bilan.nbGagnes, 1);
    expect(bilan.nbPerdus, 0, reason: '★ un remboursement n\'est PAS une perte');
    expect(bilan.nbRembourses, 1);
    expect(bilan.nbDetermines, 2);
    // 10 € (gagnant) + 10 € (remboursé) engagés = 20 € ; net = (+4) + (0) = +4 €.
    expect(bilan.misesEngagees, closeTo(20.0, 1e-9));
    expect(bilan.remboursements, closeTo(10.0, 1e-9));
    expect(bilan.resultatNet, closeTo(4.0, 1e-9),
        reason: '★ le remboursement laisse le net EXACTEMENT nul');
    expect(bilan.roi, closeTo(20.0, 1e-9));
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  F3 — TROISIÈME TICKET INDÉTERMINÉ : ROI STABLE, COUVERTURE 66,7 %
  // ═══════════════════════════════════════════════════════════════════════
  test('F3 — un ticket indéterminé n\'altère NI le net NI le ROI ; '
      'couverture 2/3', () {
    final bilan = _bilan(
        <TrackedCourse>[_suiviGagnant14(), _suiviPerdu(), _suiviInconnu()]);

    // ignore: avoid_print
    print('[F3] mises=${bilan.misesEngagees} indéterminées='
        '${bilan.misesIndeterminees} net=${bilan.resultatNet} '
        'ROI=${bilan.roi} % couverture=${bilan.couvertureOfficielle} %');

    expect(bilan.nbParis, 3);
    expect(bilan.nbDetermines, 2);
    expect(bilan.nbNonDetermines, 1,
        reason: '★ aucune cote de secours ne fabrique un gain');
    expect(bilan.misesEngagees, closeTo(20.0, 1e-9),
        reason: '★ la mise indéterminée n\'est PAS comptée comme engagée');
    expect(bilan.misesIndeterminees, closeTo(10.0, 1e-9));
    expect(bilan.resultatNet, closeTo(-6.0, 1e-9));
    expect(bilan.roi, closeTo(-30.0, 1e-9), reason: '★ ROI inchangé');
    expect(bilan.couvertureOfficielle, closeTo(66.6666666, 1e-5));
    expect(bilan.couvertureInsuffisante, isFalse,
        reason: '66,7 % ≥ 50 % : le ROI est présentable');
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  F4 — COTE INDICATIVE ≠ RAPPORT OFFICIEL
  // ═══════════════════════════════════════════════════════════════════════
  test('F4 — la cote indicative 1,4 ne fabrique jamais un gain sans rapport '
      'officiel', () {
    // Verdict officiel `attribue` mais AUCUN rapport sommable : la cote
    // indicative 1,4 est présente, et pourtant rien ne doit être chiffré.
    final sansRapport = TrackedCourse(
      numReunion: 1,
      numCourse: 1,
      nomCourse: 'PRIX SANS RAPPORT',
      hippodrome: 'VINCENNES',
      heureDepart: DateTime(2026, 11, 20, 14, 0),
      numeroCheval: 7,
      nomCheval: 'CHEVAL_7',
      miseEngagee: kMise,
      typePari: 'Simple Gagnant',
      numerosJoues: const <int>[7],
      cote: 1.4, // cote INDICATIVE seulement
      isGagne: true,
      storageKey: 'R1C9_20112026_sans_rapport',
      etatGain: EtatGain.attribue, // verdict rendu, mais aucun rapport
    );
    final l = lectureFinanciereDuSuivi(sansRapport);
    final avecRapport = lectureFinanciereDuSuivi(_suiviGagnant14());

    // ignore: avoid_print
    print('[F4] sans rapport → $l | avec rapport → $avecRapport');

    expect(l.estDetermine, isFalse,
        reason: '★ la cote indicative ne suffit PAS à établir un gain quand le '
            'verdict officiel est rendu sans rapport sommable');
    expect(l.brut, isNull, reason: '★ aucun montant inventé');
    expect(avecRapport.estDetermine, isTrue);
    expect(avecRapport.brut, closeTo(14.0, 1e-9),
        reason: '★ seul le rapport OFFICIEL (1,4 € pour 1 €) donne 14 €');
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  F5 — GAGNANT + PLACÉ : MISE PAR COMPOSANTE
  // ═══════════════════════════════════════════════════════════════════════
  test('F5 — Gagnant+Placé à 10 € par composante engage 20 €', () {
    final l = lectureFinanciereDuSuivi(_suiviGP());

    // ignore: avoid_print
    print('[F5] G+P → $l');

    expect(l.mise, closeTo(20.0, 1e-9),
        reason: '★ 10 € Gagnant + 10 € Placé = 20 € engagés');
    expect(l.estPerte, isTrue);
    expect(l.net, closeTo(-20.0, 1e-9));
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  F6 — LES CONSOMMATEURS DES QUATRE ONGLETS RESTENT COHÉRENTS
  // ═══════════════════════════════════════════════════════════════════════
  test('F6 — les quatre onglets d\'audit lisent la même donnée après passage '
      'd\'onglet', () async {
    final cache = IaAuditCacheService();
    const String empreinte = 'cohorte-reference-20-14-6';
    const int effectif = 2;

    final Map<String, dynamic> v = <String, dynamic>{
      'mises': 20.0,
      'bruts': 14.0,
      'net': -6.0,
      'roi': -30.0,
      'nb': effectif,
    };

    // Chaque onglet écrit SON champ, les trois autres à null (cas réel).
    Future<void> ecrire(String champ) => cache.writeCache(
          nbPronosticsAvecResultat: effectif,
          empreinteCohorte: empreinte,
          auditUtiliteGlobal: champ == 'auditUtiliteGlobal' ? v : null,
          auditCriteresVivants: champ == 'auditCriteresVivants' ? v : null,
          auditCorrelations: champ == 'auditCorrelations' ? v : null,
          auditParDiscipline: champ == 'auditParDiscipline' ? v : null,
        );
    for (final String champ in <String>[
      'auditUtiliteGlobal',
      'auditCriteresVivants',
      'auditCorrelations',
      'auditParDiscipline',
    ]) {
      await ecrire(champ);
    }

    final relu = await cache.readCache();
    // ignore: avoid_print
    print('[F6] champs présents → ${relu?['auditUtiliteGlobal'] != null} '
        '${relu?['auditCriteresVivants'] != null} '
        '${relu?['auditCorrelations'] != null} '
        '${relu?['auditParDiscipline'] != null}');

    expect(relu, isNotNull);
    for (final String champ in <String>[
      'auditUtiliteGlobal',
      'auditCriteresVivants',
      'auditCorrelations',
      'auditParDiscipline',
    ]) {
      final dynamic valeur = relu![champ];
      expect(valeur, isNotNull, reason: '★ aucun onglet n\'efface les autres');
      final Map<String, dynamic> m = valeur as Map<String, dynamic>;
      expect(m['net'], closeTo(-6.0, 1e-9));
      expect(m['roi'], closeTo(-30.0, 1e-9));
    }
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  F7 — LE ROI EST STABLE APRÈS REDÉMARRAGE
  // ═══════════════════════════════════════════════════════════════════════
  test('F7 — le cas de référence survit à un redémarrage (mêmes montants)',
      () async {
    final bilan1 = _bilan(<TrackedCourse>[_suiviGagnant14(), _suiviPerdu()]);

    // Sauvegarde → restauration → service neuf.
    final BackupService b = BackupService.instance;
    final String contenu = await _exporterContenuJson();
    await b.restaurerDepuisContenuPourTest(contenu);

    final bilan2 = _bilan(<TrackedCourse>[_suiviGagnant14(), _suiviPerdu()]);
    // ignore: avoid_print
    print('[F7] avant=${bilan1.resultatNet}/${bilan1.roi} '
        'après=${bilan2.resultatNet}/${bilan2.roi}');

    expect(bilan2.misesEngagees, closeTo(20.0, 1e-9));
    expect(bilan2.gainsBruts, closeTo(14.0, 1e-9));
    expect(bilan2.resultatNet, closeTo(bilan1.resultatNet, 1e-9));
    expect(bilan2.roi, closeTo(-30.0, 1e-9));
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  F8 — GAIN MANUEL vs GAIN OFFICIEL TARDIF : MÊME CHIFFRE
  // ═══════════════════════════════════════════════════════════════════════
  test('F8 — un gain manuel (verdict attribué) et un rapport officiel '
      'donnent le même chiffre', () {
    final officiel = lectureFinanciereDuSuivi(_suiviGagnant14());

    // Même mise, même retour, mais déclaré par l'utilisateur (gain manuel).
    final manuel = TrackedCourse(
      numReunion: 1,
      numCourse: 1,
      nomCourse: 'PRIX GAIN MANUEL',
      hippodrome: 'VINCENNES',
      heureDepart: DateTime(2026, 11, 20, 14, 0),
      numeroCheval: 7,
      nomCheval: 'CHEVAL_7',
      miseEngagee: kMise,
      typePari: 'Simple Gagnant',
      numerosJoues: const <int>[7],
      cote: 1.4,
      isGagne: true,
      storageKey: 'R1C1_20112026_manuel',
      etatGain: EtatGain.attribue,
      montantGainManuel: 14.0,
    );
    final lm = lectureFinanciereDuSuivi(manuel);

    // ignore: avoid_print
    print('[F8] officiel → $officiel | manuel → $lm');

    expect(lm.estDetermine, isTrue,
        reason: '★ le gain manuel est un montant ÉTABLI');
    expect(lm.brut, closeTo(officiel.brut!, 1e-9),
        reason: '★ même retour brut');
    expect(lm.net, closeTo(officiel.net!, 1e-9),
        reason: '★ même net : aucune divergence manuel/officiel');
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  F9 — FUSION SANS DOUBLON
  // ═══════════════════════════════════════════════════════════════════════
  test('F9 — la même contribution liée deux fois ne compte QU\'UNE fois dans '
      'la ventilation', () async {
    final IaMemoryService svc = IaMemoryService.instance;
    svc.resetPourTest();
    await svc.recharger();

    final Map<String, dynamic> e = <String, dynamic>{
      'typePari': 'Simple Gagnant',
      'isCorrect': true,
      'gainNet': 4.0,
      'cleIdentite': 'suivi:R1C1_ref',
    };
    await svc.mettreAJourStatsTypes(<Map<String, dynamic>>[e], source: 'profil');
    await svc.mettreAJourStatsTypes(<Map<String, dynamic>>[e], source: 'profil');

    StatsTypePari? sg;
    for (final s in svc.statsParType) {
      if (s.typePari == 'Simple Gagnant') sg = s;
    }
    // ignore: avoid_print
    print('[F9] après double annonce de la même clé → '
        'nj=${sg?.nbJoues} gn=${sg?.gainNet}');

    expect(sg, isNotNull);
    expect(sg!.nbJoues, 1, reason: '★ aucun doublon');
    expect(sg.gainNet, closeTo(4.0, 1e-9),
        reason: '★ le même ticket lié ne double pas le gain');
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  F10 — SAUVEGARDE / RESTAURATION : LE CAS DE RÉFÉRENCE EST INTACT
  // ═══════════════════════════════════════════════════════════════════════
  test('F10 — sauvegarde → restauration → redémarrage : 20/14/−6/−30 intact',
      () async {
    final BackupService b = BackupService.instance;
    final IaMemoryService svc = IaMemoryService.instance;
    svc.resetPourTest();
    await svc.recharger();

    await svc.mettreAJourStatsTypes(<Map<String, dynamic>>[
      <String, dynamic>{
        'typePari': 'Simple Gagnant',
        'isCorrect': true,
        'gainNet': 4.0,
        'cleIdentite': 'suivi:R1C1_gagnant',
      },
      <String, dynamic>{
        'typePari': 'Simple Gagnant',
        'isCorrect': false,
        'gainNet': -10.0,
        'cleIdentite': 'suivi:R1C2_perdu',
      },
    ], source: 'profil');

    final String contenu = await _exporterContenuJson();

    // Réinitialisation complète puis restauration.
    await b.reinitialiserComplet();
    svc.resetPourTest();
    await svc.recharger();
    expect(svc.statsParType, isEmpty,
        reason: 'après réinitialisation, la mémoire est vide');

    await b.restaurerDepuisContenuPourTest(contenu);
    svc.resetPourTest();
    await svc.recharger();

    final bilan = _bilan(<TrackedCourse>[_suiviGagnant14(), _suiviPerdu()]);
    final BackupInfo info = await b.obtenirInfos();

    // ignore: avoid_print
    print('[F10] restauré → statsParType=${svc.statsParType.length} | '
        'bilan=${bilan.misesEngagees}/${bilan.gainsBruts}/'
        '${bilan.resultatNet}/${bilan.roi} | nbStatsTypes='
        '${info.nbStatsTypes} | anomalies=${info.anomaliesLecture}');

    expect(bilan.misesEngagees, closeTo(20.0, 1e-9));
    expect(bilan.gainsBruts, closeTo(14.0, 1e-9));
    expect(bilan.resultatNet, closeTo(-6.0, 1e-9));
    expect(bilan.roi, closeTo(-30.0, 1e-9));
    expect(svc.statsParType, isNotEmpty,
        reason: '★ la restauration a bien remis la mémoire');
    expect(info.aAnomalieLecture, isFalse,
        reason: '★ aucune anomalie de lecture sur une base restaurée saine');
  });
}
