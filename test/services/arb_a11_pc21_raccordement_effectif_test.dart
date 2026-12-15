// ═══════════════════════════════════════════════════════════════════════════
//  PC-21 — PREUVE DU RACCORDEMENT EFFECTIF DU LECTEUR DE COHORTE
// ═══════════════════════════════════════════════════════════════════════════
//
//  Exigence : « Ne déclarez pas PC-21 terminé tant que le raccordement
//  effectif n'est pas démontré. »
//
//  Ce harnais ne teste AUCUNE mathématique nouvelle. Il prouve une seule
//  chose, de bout en bout et sur une base SQLite réelle :
//
//    une cote ÉCRITE À T₀ par le cycle authentique
//      → se retrouve dans `c56_pronostic_initial.contenu['cotes_t0']`
//      → est LUE par `lireCohorteProbabilites` (source canonique unique)
//      → produit une espérance de rendement net p_victoire·cote − 1 NON NULLE
//        pour les numéros cotés, et un MOTIF DISTINCT pour les non cotés.
//
//  ⚠️ Contre-épreuve obligatoire (R-3) : sans cote écrite, la MÊME lecture
//     rend `cote_non_conservee_dans_c56` et zéro espérance exploitable.
//     Sans elle, un lecteur qui inventerait une cote passerait le test.
// ═══════════════════════════════════════════════════════════════════════════
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:pronostic_hippique/data/connaissances/_adapters/depot_sqlite.dart';
import 'package:pronostic_hippique/data/connaissances/_adapters/pont_elo.dart';
import 'package:pronostic_hippique/data/connaissances/_core/identifiants.dart'
    show cleCourseIdentite;
import 'package:pronostic_hippique/models/zt_models.dart';
import 'package:pronostic_hippique/services/backup_service.dart';
import 'package:pronostic_hippique/services/coordination_restauration.dart';
import 'package:pronostic_hippique/services/cote_tracker_service.dart';
import 'package:pronostic_hippique/services/ia_memory_service.dart';
import 'package:pronostic_hippique/services/ia_pronostic_engine.dart';
import 'package:pronostic_hippique/services/laboratoire/diagnostic_probabilites_cohorte.dart';
import 'package:pronostic_hippique/services/laboratoire/lecture_cohorte_probabilites.dart';
import 'package:pronostic_hippique/services/raccordement_cycle_t0.dart';

class _FauxChemins extends PathProviderPlatform {
  _FauxChemins(this.chemin);
  final String chemin;
  @override
  Future<String?> getApplicationDocumentsPath() async => chemin;
  @override
  Future<String?> getTemporaryPath() async => chemin;
  @override
  Future<String?> getApplicationSupportPath() async => chemin;
}

final DateTime kT0 = () {
  final DateTime n = DateTime.now();
  return DateTime(n.year, n.month, n.day, n.hour, n.minute);
}();
final DateTime kDepart = kT0.add(const Duration(minutes: 25));
const int kReunion = 4;
const int kCourse = 7;

String _jour(DateTime d) => '${d.day.toString().padLeft(2, '0')}'
    '${d.month.toString().padLeft(2, '0')}${d.year}';
String _iso(DateTime d) => '${d.year.toString().padLeft(4, '0')}-'
    '${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

ZtPartant _p(int n, {required String cote}) => ZtPartant(
      numero: '$n',
      nom: 'CHEVAL_$n',
      driver: 'D$n',
      entraineur: 'E$n',
      proprietaire: 'P$n',
      gains: '${1000 * n}',
      record: '1\'10"${n % 10}',
      musique: '1a2a3a${(n % 5) + 1}a',
      cote: cote,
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

ZtCourse _course(Map<int, String> cotes) => ZtCourse(
      numCourse: kCourse,
      anchor: 'R${kReunion}C$kCourse',
      nom: 'PRIX_ARB_A11_PC21',
      heure: '${kDepart.hour.toString().padLeft(2, '0')}:'
          '${kDepart.minute.toString().padLeft(2, '0')}',
      distance: '2700',
      prix: '50000',
      type: 'Trot Attelé',
      piste: 'Sable',
      categorie: 'D',
      isQuinte: true,
      pronosticZt: const <int>[1, 2, 3, 4, 5],
      partants: List<ZtPartant>.generate(
          8, (int i) => _p(i + 1, cote: cotes[i + 1] ?? '')),
      dateStr: _jour(kDepart),
    );

/// Retire tout commentaire (`//` de fin de ligne compris) avant un contrôle.
String _sansCommentaires(String source) => source
    .split('\n')
    .map((String l) => l.contains('//') ? l.substring(0, l.indexOf('//')) : l)
    .join('\n');

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory racine;
  late String cle;

  setUpAll(sqfliteFfiInit);

  DepotSqlite depot() => PontElo.instance.depotPourSauvegarde!;

  setUp(() async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    BackupService.reinitialiserNomsPourTest();
    CoordinationRestauration.instance.reinitialiserPourTest();
    await IaMemoryService.instance.recharger();
    await PontElo.instance.fermer();
    racine = Directory.systemTemp.createTempSync('arb_a11_pc21_');
    PathProviderPlatform.instance = _FauxChemins(racine.path);
    PontElo.instance.utiliserFabrique(databaseFactoryFfi);
    expect(await PontElo.instance.ouvrir(racineForcee: racine.path), isTrue);
    cle = cleCourseIdentite(
        dateCourse: _iso(kDepart), reunion: kReunion, course: kCourse);
    CoteTrackerService.instance.arreter();
    await CoteTrackerService.instance.viderCachePourResetComplet();
  });

  tearDown(() async {
    CoordinationRestauration.instance.reinitialiserPourTest();
    CoteTrackerService.instance.arreter();
    await CoteTrackerService.instance.viderCachePourResetComplet();
    await PontElo.instance.fermer();
    if (racine.existsSync()) racine.deleteSync(recursive: true);
  });

  /// Écrit un pronostic initial à T₀ par le cycle AUTHENTIQUE (aucun INSERT
  /// manuel) et rend l'identifiant créé.
  Future<String> capturerA(ZtCourse c) async {
    final ResultatRaccordementT0 t0 =
        await RaccordementCycleT0(depot: depot()).capturerSiAbsent(
      c,
      partantsProduits: IaPronosticEngine.analyserCourse(c),
      instantReference: kT0,
    );
    expect(t0.issue, IssueRaccordementT0.captureEcrite, reason: '$t0');
    final List<Map<String, Object?>> l = await depot().requeteBruteParametree(
      'SELECT id FROM c56_pronostic_initial WHERE cle_identite = ?',
      <Object?>[cle],
    );
    return l.first['id'] as String;
  }

  test('PC21-R1 — la cote écrite à T₀ atteint le calcul par la source canonique',
      () async {
    // Cotes de T₀ : deux valeurs exploitables, une chaîne vide (absente), et
    // les numéros 1/4/5/6/7 non renseignés du tout.
    const Map<int, String> kCotes = <int, String>{
      2: '7,5',
      3: '',
      8: '150',
    };
    final ZtCourse c = _course(kCotes);
    final String idPi = await capturerA(c);

    // ── 1. La source canonique porte bien les cotes, dans `contenu` ─────────
    final List<Map<String, Object?>> ligne = await depot()
        .requeteBruteParametree(
            'SELECT contenu FROM c56_pronostic_initial WHERE id = ?',
            <Object?>[idPi]);
    final String contenu = ligne.first['contenu'] as String;
    expect(contenu.contains('cotes_t0'), isTrue,
        reason: 'la clé `cotes_t0` est écrite par le cycle à T₀');
    expect(contenu.contains('7,5'), isTrue,
        reason: 'le TEXTE de la décote est conservé tel quel');

    // ── 2. Le lecteur de cohorte rend une espérance CALCULÉE ────────────────
    final LectureCohorte lecture =
        await lireCohorteProbabilites(depot: depot());
    expect(lecture.estDisponible, isTrue,
        reason: 'motif: ${lecture.motifIndisponibilite}');
    final DiagnosticCohorte d = lecture.cohorte!;

    expect(d.nbCoursesLues, 1);
    expect(d.lignes.length, 1,
        reason: 'la course est mesurée et présente dans la cohorte');
    //   ⚠️ La course n'a PAS encore couru (aucune arrivée enregistrée) : elle est
    //      donc exclue de la log-loss pour ce motif — et pour CELUI-LÀ seulement.
    //      Si l'absence de cote excluait aussi de la log-loss, le motif suivant
    //      le révélerait.
    expect(d.nbCoursesMesurables, 0);
    expect(d.exclusions[kMotifSansArrivee], 1,
        reason: 'seul motif d\'exclusion : l\'arrivée inconnue');
    expect(d.exclusions.containsKey(kMotifBeneficeCoteAbsente), isFalse,
        reason: 'une cote absente n\'est PAS un motif d\'exclusion de la '
            'log-loss');
    expect(d.logLossParCourseSoftmax, isNull,
        reason: 'aucune arrivée ⇒ pas de log-loss, et c\'est indépendant '
            'des cotes');
    final MesureCourseProbabilites m = d.lignes.single;

    // Le raccordement effectif : une valeur NUMÉRIQUE, non nulle, distincte
    // pour chaque numéro coté — elle ne peut venir que de `cotes_t0`.
    final BeneficeNet b2 = m.beneficeNet['2']!;
    final BeneficeNet b8 = m.beneficeNet['8']!;
    expect(b2.estDisponible, isTrue, reason: 'cote 7,5 relue : ${b2.motif}');
    expect(b8.estDisponible, isTrue, reason: 'cote 150 relue : ${b8.motif}');
    expect(b2.cote, 7.5, reason: 'le multiplicateur publié vient du TEXTE lu');
    expect(b8.cote, 150.0);
    expect(b2.valeur! < b8.valeur!, isTrue,
        reason: 'deux cotes différentes ⇒ deux espérances différentes : '
            'la valeur dépend bien de la cote lue');

    // ── 3. Les numéros non cotés sont EXCLUS avec un motif, jamais à zéro ───
    for (final String n in <String>['1', '4', '5', '6', '7']) {
      final BeneficeNet b = m.beneficeNet[n]!;
      expect(b.estDisponible, isFalse, reason: 'n° $n non coté');
      expect(b.motif, kMotifBeneficeCoteAbsente, reason: 'n° $n');
      expect(b.valeur, isNull, reason: 'jamais un zéro');
    }
    //   ★★ PC-21 / §3.3 — LE N° 3 A UNE COTE À T₀ MAIS SON TEXTE EST VIDE.
    //
    //   ⚠️ `IaPronosticEngine` écrit une entrée `CoteT0` pour CHAQUE partant,
    //      avec `texte: p.cote`. Un texte vide signifie donc que le PMU n'a
    //      fourni AUCUNE cote à T₀ : c'est une ABSENCE, pas une corruption.
    //      Le confondre avec « illisible » inventerait un défaut de lecture.
    expect(m.beneficeNet['3']!.estDisponible, isFalse);
    expect(
      m.beneficeNet['3']!.motif,
      kMotifBeneficeCoteAbsente,
      reason: 'texte vide à T₀ = cote non fournie par le PMU, donc ABSENTE',
    );
    expect(m.beneficeNet['3']!.valeur, isNull,
        reason: 'aucune valeur de repli n\'est inventée');

    // ── 4. L'agrégat COMPTE en chevaux ──────────────────────────────────────
    expect(d.nbEsperancesExploitables, 2);
    expect(d.nbEsperancesNonExploitables, 6,
        reason: '8 partants − 2 exploitables');
    expect(d.motifsEsperanceExclusion[kMotifBeneficeCoteAbsente], 6,
        reason: 'numéros 1, 3, 4, 5, 6, 7 : aucun texte de cote à T₀');
    expect(
      d.motifsEsperanceExclusion.containsKey(kMotifBeneficeCoteIllisible),
      isFalse,
      reason: 'aucune cote CORROMPUE dans ce jeu : le motif illisible ne doit '
          'pas apparaître (preuve de non-assimilation dans l\'autre sens)',
    );
    expect(
      d.motifsEsperanceExclusion[kMotifBeneficeCoteNonConservee] ?? 0,
      0,
      reason: 'la course PORTE une structure de cotes : '
          'aucun motif global ne doit apparaître',
    );

    // ── 5. La mesure SPORTIVE reste valide : l'exclusion d'une cote ne
    //      supprime ni la distribution de victoire, ni la course elle-même.
    expect(m.victoireSoftmax.probabilites.length, 8,
        reason: 'la distribution de victoire survit aux cotes manquantes');
    expect(m.paiementSoftmax.length, 8);
    expect(m.effectif, 8);
    expect(m.motifExclusionLogLoss, kMotifSansArrivee,
        reason: 'motif d\'exclusion sportif, jamais un motif de cote');
  });

  test('PC21-R2 — contre-épreuve : sans structure de cotes, rien n\'est calculé',
      () async {
    //   ⚠️ On ne se contente pas de laisser les cotes vides : on SIMULE un
    //      instantané historique, écrit AVANT PC-21, dont le `contenu` ne porte
    //      aucune clé `cotes_t0`. C'est le seul cas qui doit rendre le motif
    //      GLOBAL « non conservée ».
    final ZtCourse c = _course(const <int, String>{2: '7,5'});
    final String idPi = await capturerA(c);

    final List<Map<String, Object?>> lu = await depot()
        .requeteBruteParametree(
            'SELECT contenu FROM c56_pronostic_initial WHERE id = ?',
            <Object?>[idPi]);
    final Map<String, Object?> contenu =
        (jsonDecode(lu.first['contenu'] as String) as Map)
            .cast<String, Object?>();
    expect(contenu.containsKey('cotes_t0'), isTrue,
        reason: 'témoin : la clé existe avant la simulation d\'historique');
    contenu.remove('cotes_t0');
    await depot().requeteBruteParametree(
      'UPDATE c56_pronostic_initial SET contenu = ? WHERE id = ?',
      <Object?>[jsonEncode(contenu), idPi],
    );

    final LectureCohorte lecture =
        await lireCohorteProbabilites(depot: depot());
    expect(lecture.estDisponible, isTrue);
    final DiagnosticCohorte d = lecture.cohorte!;

    expect(d.nbEsperancesExploitables, 0,
        reason: 'aucune cote conservée : rien n\'est calculable');
    expect(d.nbEsperancesNonExploitables, 8);
    expect(d.motifsEsperanceExclusion[kMotifBeneficeCoteNonConservee], 8,
        reason: 'motif GLOBAL, un par partant');
    expect(
        d.motifsEsperanceExclusion.containsKey(kMotifBeneficeCoteAbsente),
        isFalse,
        reason: 'aucune confusion entre « non conservée » et « absente »');
    for (final BeneficeNet b in d.lignes.single.beneficeNet.values) {
      expect(b.valeur, isNull, reason: 'jamais zéro');
    }
    //   Et la cote n\'est PAS inventée depuis le score : le n° 2 avait une cote
    //   à T₀, elle n\'est plus lisible, elle n\'est donc pas restituée.
    expect(d.lignes.single.beneficeNet['2']!.estDisponible, isFalse);
  });

  test('PC21-R4 — une cote CONSERVÉE mais ILLISIBLE n\'est jamais « absente »',
      () async {
    //   ★★ PC-21 / §3.3 — CONTRE-ÉPREUVE OBLIGATOIRE.
    //
    //   Sans ce test, un lecteur qui ne produirait JAMAIS
    //   `cote_conservee_illisible` passerait toute la suite : R1 ne vérifie que
    //   l'absence, R2 que le motif global. On écrit donc ici une cote dont le
    //   TEXTE EXISTE mais n'est pas convertible.
    //
    //   ⚠️ La valeur est écrite DANS `cotes_t0` après capture, sans passer par
    //      `ZtPartant` : on simule ainsi une cote réellement collectée auprès
    //      du PMU dont le texte s'est révélé inexploitable. C'est la seule
    //      façon de distinguer « le PMU n'a rien envoyé » (texte vide) de
    //      « le PMU a envoyé quelque chose d'illisible » (texte non numérique).
    final ZtCourse c = _course(const <int, String>{2: '7,5', 4: '150'});
    final String idPi = await capturerA(c);

    final List<Map<String, Object?>> lu = await depot()
        .requeteBruteParametree(
            'SELECT contenu FROM c56_pronostic_initial WHERE id IN (?)',
            <Object?>[idPi]);
    final Map<String, Object?> contenu =
        (jsonDecode(lu.first['contenu'] as String) as Map)
            .cast<String, Object?>();
    final Object? cotesBrutes = contenu['cotes_t0'];
    expect(cotesBrutes, isA<Map>(), reason: 'témoin : la structure existe');
    final Map<String, Object?> cotesT0 =
        (cotesBrutes! as Map).cast<String, Object?>();
    final List<Object?> valeurs =
        (cotesT0['valeurs']! as List<Object?>).toList();
    //   On remplace le texte du n° 4 par une chaîne NON NUMÉRIQUE : la cote a
    //   bien été collectée (elle est présente), mais elle est illisible.
    bool remplace = false;
    for (int i = 0; i < valeurs.length; i++) {
      final Map<String, Object?> e =
          (valeurs[i]! as Map).cast<String, Object?>();
      if (e['numero'] == '4') {
        e['cote'] = 'NON_LISIBLE';
        valeurs[i] = e;
        remplace = true;
      }
    }
    expect(remplace, isTrue, reason: 'témoin : le n° 4 est bien dans cotes_t0');
    cotesT0['valeurs'] = valeurs;
    contenu['cotes_t0'] = cotesT0;
    await depot().requeteBruteParametree(
      'UPDATE c56_pronostic_initial SET contenu = ? WHERE id = ?',
      <Object?>[jsonEncode(contenu), idPi],
    );

    final LectureCohorte lecture =
        await lireCohorteProbabilites(depot: depot());
    expect(lecture.estDisponible, isTrue,
        reason: 'motif: ${lecture.motifIndisponibilite}');
    final DiagnosticCohorte d = lecture.cohorte!;
    final MesureCourseProbabilites m = d.lignes.single;

    //   ① La cote exploitable reste exploitable.
    expect(m.beneficeNet['2']!.estDisponible, isTrue,
        reason: '${m.beneficeNet['2']!.motif}');

    //   ② La cote corrompue est déclarée ILLISIBLE, jamais absente.
    final BeneficeNet b4 = m.beneficeNet['4']!;
    expect(b4.estDisponible, isFalse,
        reason: 'une cote illisible n\'est pas exploitable');
    expect(b4.motif, kMotifBeneficeCoteIllisible,
        reason: 'la cote EXISTE et son texte est inexploitable : '
            'c\'est le motif illisible, pas le motif absent');
    expect(b4.motif, isNot(kMotifBeneficeCoteAbsente),
        reason: 'l\'assimilation illisible → absente est ce qui est corrigé');
    expect(b4.valeur, isNull, reason: 'aucune valeur inventée');

    //   ③ Les numéros réellement non fournis restent ABSENTS.
    for (final String n in <String>['1', '3', '5', '6', '7', '8']) {
      expect(m.beneficeNet[n]!.motif, kMotifBeneficeCoteAbsente,
          reason: 'n° $n : aucun texte de cote à T₀');
    }

    //   ④ L'agrégat compte les deux causes SÉPARÉMENT, et le total reste
    //      cohérent : 8 partants, 1 exploitable, 1 illisible, 6 absents.
    expect(d.nbEsperancesExploitables, 1);
    expect(d.nbEsperancesNonExploitables, 7);
    expect(d.motifsEsperanceExclusion[kMotifBeneficeCoteIllisible], 1,
        reason: 'le n° 4, et lui seul');
    expect(d.motifsEsperanceExclusion[kMotifBeneficeCoteAbsente], 6,
        reason: 'les 6 numéros sans aucun texte');
  });

  test('PC21-R3 — le lecteur ne lit JAMAIS les dividendes officiels', () async {
    //   Garde statique : le lecteur de cohorte ne doit pas référencer
    //   `cotesPmuParNumero` / `coteFavoriPmu`. Ces champs sont des DIVIDENDES
    //   définitifs d'après-course, interdits comme source de cote avant-course.
    //   ⚠️ Les commentaires sont retirés AVANT le contrôle, sinon la phrase qui
    //      interdit la confusion déclencherait son propre test.
    final String src = _sansCommentaires(File(
      'lib/services/laboratoire/lecture_cohorte_probabilites.dart',
    ).readAsStringSync());
    expect(src.contains('cotesPmuParNumero'), isFalse);
    expect(src.contains('coteFavoriPmu'), isFalse);
    //   Et il ne fabrique aucune cote : aucun littéral numérique de repli.
    expect(src.contains('?? 0.0'), isFalse);
    //   Témoin positif : la lecture de la source canonique est bien présente,
    //   sinon un fichier vide satisferait la garde.
    expect(src.contains('cotes_t0'), isTrue);
    expect(src.contains('InstantaneT0.lireCotesT0'), isTrue);
  });
}
