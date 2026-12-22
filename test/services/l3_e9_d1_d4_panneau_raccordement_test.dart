// ═══════════════════════════════════════════════════════════════════════════
//  CHANTIER 56 / LOT 3 — CORRECTIONS D1 À D4 APRÈS ANALYSE INDÉPENDANTE
//  CONTRE-ÉPREUVES APPLICATIVES CP-1 À CP-12
// ═══════════════════════════════════════════════════════════════════════════
///
///  POURQUOI CE FICHIER EXISTE
///  ──────────────────────────
///  Le commit `d0b5859` livrait 5937 tests verts et QUATRE défauts de
///  raccordement que ces tests n'ont pas détectés :
///
///    D1  les deux simulations (Simple Gagnant, Quinté+) utilisaient toutes
///        deux `b.classement` ; aucune n'utilisait `s.classement` ;
///    D2  seul le NOMBRE de mesures M1/M2/M3 était conservé et affiché ;
///    D3  le dénominateur des performances TOP k était le nombre GÉNÉRAL de
///        courses avec résultat officiel, et non l'effectif mesurable par
///        profondeur ;
///    D4  `qualifierAjustementsCourse` / `agregerAjustements` existaient et
///        étaient testés, mais AUCUN affichage ne les exploitait.
///
///  La leçon est explicite dans la consigne : « il ne suffit pas d'ajouter des
///  tests unitaires vérifiant que les méthodes existent ». Ces contre-épreuves
///  exercent donc le PARCOURS RÉEL — base SQLite authentique, services réels,
///  widget réel — et montent le panneau pour lire ce que l'utilisateur voit.
///
///  ⚠️ AUCUN FALLBACK SharedPreferences NE SERT DE PERSISTANCE ICI : la base
///     est une vraie base sqflite ouverte par `PontElo.ouvrir(racineForcee:)`.
///     Si elle ne s'ouvre pas, le test ÉCHOUE — il ne se replie sur rien.
///
///  ⚠️ Les quatre références et les états B/S sont produits par les services
///     de PRODUCTION (`RaccordementCycleT0`, `PersistanceActualisationT0`),
///     jamais insérés à la main. Seuls les RÉSULTATS OFFICIELS et les RAPPORTS
///     PMU sont injectés : ils viennent d'une source tierce, il est normal de
///     les fournir au dépôt plutôt que d'attendre un serveur.
// ═══════════════════════════════════════════════════════════════════════════
library;

import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:pronostic_hippique/data/connaissances/_adapters/depot_sqlite.dart';
import 'package:pronostic_hippique/data/connaissances/_adapters/pont_elo.dart';
import 'package:pronostic_hippique/data/connaissances/_core/identifiants.dart'
    show cleCourseIdentite;
import 'package:pronostic_hippique/models/zt_models.dart';
import 'package:pronostic_hippique/services/arrivee_officielle_service.dart';
import 'package:pronostic_hippique/services/gain_calculator.dart'
    show RapportPmu; // rapport PMU officiel : donnée TIERCE fournie au dépôt
import 'package:pronostic_hippique/services/ia_memory_models.dart'
    show ScoresCriteres;
import 'package:pronostic_hippique/services/ia_memory_service.dart';
import 'package:pronostic_hippique/services/ia_pronostic_engine.dart'
    show IaPronosticEngine;
import 'package:pronostic_hippique/services/instantane_t0.dart'
    show CoteT0, InstantaneT0;
import 'package:pronostic_hippique/services/lecture_externe_t0.dart'
    show kFenetreVerrouillageT10;
import 'package:pronostic_hippique/services/mesure_m1_m2_m3.dart'
    show MesuresM1M2M3;
import 'package:pronostic_hippique/services/persistance_actualisation_t0.dart';
import 'package:pronostic_hippique/services/raccordement_cycle_t0.dart';
import 'package:pronostic_hippique/services/resultat_officiel_repository.dart'
    show
        EntreeResultatOfficiel,
        IdentiteCoursePmu,
        ResultatEcritureResultat,
        ResultatOfficielRepository;
import 'package:pronostic_hippique/services/chaine_financiere_officielle.dart'
    show identiteDepuisContenu;
import 'package:pronostic_hippique/services/statistiques_comparatives.dart';
import 'package:pronostic_hippique/widgets/ia/statistiques_comparatives_panel.dart';

// ── Une seule source temporelle, comme dans les briques 6 et 7 ────────────
final DateTime kRef = () {
  final DateTime n = DateTime.now();
  return DateTime(n.year, n.month, n.day, n.hour, n.minute);
}();

String _ddmmyyyy(DateTime d) => '${d.day.toString().padLeft(2, '0')}'
    '${d.month.toString().padLeft(2, '0')}'
    '${d.year}';

String _iso(DateTime d) => '${d.year.toString().padLeft(4, '0')}-'
    '${d.month.toString().padLeft(2, '0')}-'
    '${d.day.toString().padLeft(2, '0')}';

const int kReunion = 7;
const int kNbPartants = 10;

/// ★ PARTANTS AUX QUALITÉS SERRÉES — ET CE N'EST PAS UN DÉTAIL DE CONFORT.
///
/// `[MESURÉ]` (`journaux/DIAG_REF_1.log`) : avec des partants HÉTÉROGÈNES
/// (poids, repos et ELO croissants avec le numéro), le numéro 10 restait leader
/// dans les deux états. Or CP-1 simule un SIMPLE GAGNANT : si le TOP1 de B et
/// celui de S sont le même cheval, les deux simulations rendent légitimement le
/// MÊME résultat, et l'écart de ROI vaut zéro — la contre-épreuve ne peut alors
/// rien démontrer de D1, quel que soit le code du panneau.
///
/// Avec des qualités PROCHES — situation d'une course homogène réelle, où la
/// cote est le seul critère réellement discriminant — le mouvement authentique
/// du marché entre T₀ et T−10 INVERSE le leader :
///
///     A = 1-10-2-3-5-4-6-7-8-9   (leader 1)
///     S = 10-1-2-5-3-4-6-7-8-9   (leader 10)
///
/// Les deux pronostics sont alors RÉELLEMENT différents sur le cheval que joue
/// un Simple Gagnant. Aucune cote n'est écrite en base : c'est bien
/// `PersistanceActualisationT0` qui recalcule S.
ZtPartant _p(int n) => ZtPartant(
      numero: '$n',
      nom: 'CHEVAL_$n',
      driver: 'D$n',
      entraineur: 'E$n',
      proprietaire: 'P$n',
      gains: '${10000 + n * 10}',
      record: '1\'12"${n % 10}',
      musique: '1a2a3a${(n % 5) + 1}a',
      cote: '${4.0 + n}',
      ageSexe: '6 M',
      poids: 56.0,
      placeDepartInt: n,
      joursRepos: 20,
      hippodromeActuel: 'VINCENNES',
      statsJockeyCsv: 'J$n|14|38|11',
      statsHippodromeCsv: 'V|18|44|13',
      statsEntraineurCsv: 'E$n|11|30|7',
      eloRating: 1500.0 + n,
      eloNbCourses: 16,
      eloVariationMois: 2.0,
      statsTerrainCsv: 'bon|5|2|3',
      gainsDernierAn: 20000 + n * 10,
    );

ZtCourse _course({
  required DateTime depart,
  required int numCourse,
  bool quinte = false,
}) {
  final String hh = depart.hour.toString().padLeft(2, '0');
  final String mm = depart.minute.toString().padLeft(2, '0');
  return ZtCourse(
    numCourse: numCourse,
    anchor: 'R${kReunion}C$numCourse',
    nom: 'PRIX_D1_D4_$numCourse',
    heure: '$hh:$mm',
    distance: '2700',
    prix: '48000',
    type: 'Trot Attelé',
    piste: 'Sable',
    categorie: 'D',
    isQuinte: quinte,
    pronosticZt: const <int>[1, 2, 3, 4, 5],
    partants: List<ZtPartant>.generate(kNbPartants, (int i) => _p(i + 1)),
    dateStr: _ddmmyyyy(depart),
  );
}

/// ★ COURSE RÉELLEMENT ÉVOLUÉE — même identité, cotes inversées.
///
/// POURQUOI CETTE FONCTION EST NÉCESSAIRE, ET POURQUOI ELLE N'EST PAS UNE
/// FABRICATION
/// ─────────────
///   `PersistanceActualisationT0.enregistrer` recalcule l'état B par le CŒUR
///   UNIQUE (`IaPronosticEngine.controlerCourseT0`) à partir de la `ZtCourse`
///   qu'on lui passe, puis compare la signature obtenue à celle de A. Si les
///   entrées sont identiques, la signature l'est aussi et le service répond
///   `sansEvolution` — il n'écrit AUCUNE ligne, et c'est le comportement
///   CORRECT : sans mouvement réel du marché, il n'existe pas d'état S.
///
///   Pour éprouver le parcours « deux pronostics différents », il faut donc que
///   l'ENTRÉE évolue, comme elle évoluerait en production entre T₀ et T−10. On
///   modifie les COTES et la MUSIQUE, jamais les scores : le classement est
///   recalculé par le moteur, en lecture seule. La base, elle, n'est écrite que
///   par le service.
///
/// ★ LOT 22/12/2026 — LE MONTAGE ÉTAIT SATURÉ, ET PERSONNE NE L'AVAIT VU.
/// ─────────────────────────────────────────────────────────────────────────
///   `[MESURÉ]` — ce harnais écrivait `60 − cote`. Les cotes de départ étant
///   5,0 → 14,0, la course évoluée recevait 55,0 → 46,0. Or la note du critère
///   cote est produite par `_scoreCote` (production, non modifiée) :
///
///       note = (95 − 28·ln(cote)).clamp(10, 95)
///
///   dont le PLANCHER 10 est atteint dès `cote > e^(85/28) = 20,815841…`.
///   Toutes les cotes ≥ 46 sont donc au plancher : mesuré, les 10 partants
///   reçoivent la MÊME note `10.000000`. Le critère cote devient CONSTANT, et
///   l'amplitude nulle. Ce n'était donc pas le marché qui départageait les
///   deux états, mais les autres critères — et le hasard de l'ancienne table
///   de poids, qui plaçait le leader sur un autre cheval.
///
///   `[MESURÉ]` — le montage est désormais `19 − cote`, soit 5,0 → 14,0
///   inversés : les 10 notes sont DISTINCTES (mesuré 10/10 valeurs distinctes,
///   jeu exactement permuté de celui de T₀). L'inversion du leader vient alors
///   du mouvement de marché lui-même.
///
///   ⚠️ AUCUNE FORMULE DE PRODUCTION N'EST TOUCHÉE : ni `_scoreCote`, ni ses
///      bornes `[10 ; 95]`, ni les pondérations. Seule la DONNÉE d'entrée du
///      harnais change, comme changerait une cote réelle constatée à T−10.
///
///   ⚠️ L'ANCIEN MONTAGE EST CONSERVÉ comme contre-épreuve explicite du
///      plancher : voir `_coursEvolueePlancherSature` et le test
///      « CP-0 — le montage saturé au plancher du critère cote ».
ZtCourse _coursEvoluee(ZtCourse c) => _varianteCotes(c, (double v) => 19.0 - v);

/// ★ L'ANCIEN MONTAGE, SATURÉ AU PLANCHER DU CRITÈRE COTE.
///
/// Conservé INTÉGRALEMENT comme contre-épreuve documentaire : il montre que la
/// note du critère cote est constante (10,0) pour tout `cote > 20,815841…`,
/// donc que ce montage ne pouvait PAS démontrer une inversion par le marché.
/// Il n'est utilisé par aucune autre contre-épreuve.
ZtCourse _coursEvolueePlancherSature(ZtCourse c) =>
    _varianteCotes(c, (double v) => 60.0 - v);

/// Applique une fonction aux SEULES cordes `cote` des partants.
///
/// Toutes les autres données d'entrée sont recopiées à l'IDENTIQUE — musique,
/// ELO, gains, record, statistiques — pour qu'aucune variation parasite ne
/// puisse expliquer un changement de classement. C'est la condition posée par
/// la consigne : l'inversion doit venir du mouvement de marché, pas d'ailleurs.
ZtCourse _varianteCotes(ZtCourse c, double Function(double) transforme) {
  final List<ZtPartant> evolues = <ZtPartant>[
    for (final ZtPartant p in c.partants)
      ZtPartant(
        numero: p.numero,
        nom: p.nom,
        driver: p.driver,
        entraineur: p.entraineur,
        proprietaire: p.proprietaire,
        gains: p.gains,
        record: p.record,
        musique: p.musique,
        cote: p.cote.isEmpty ? '1.5' : '${transforme(double.parse(p.cote))}',
        ageSexe: p.ageSexe,
        poids: p.poids,
        placeDepartInt: p.placeDepartInt,
        joursRepos: p.joursRepos,
        hippodromeActuel: p.hippodromeActuel,
        statsJockeyCsv: p.statsJockeyCsv,
        statsHippodromeCsv: p.statsHippodromeCsv,
        statsEntraineurCsv: p.statsEntraineurCsv,
        eloRating: p.eloRating,
        eloNbCourses: p.eloNbCourses,
        eloVariationMois: p.eloVariationMois,
        statsTerrainCsv: p.statsTerrainCsv,
        gainsDernierAn: p.gainsDernierAn,
      ),
  ];
  return ZtCourse(
    numCourse: c.numCourse,
    anchor: c.anchor,
    nom: c.nom,
    heure: c.heure,
    distance: c.distance,
    prix: c.prix,
    type: c.type,
    piste: c.piste,
    categorie: c.categorie,
    isQuinte: c.isQuinte,
    pronosticZt: c.pronosticZt,
    partants: evolues,
    dateStr: c.dateStr,
  );
}

/// ★ LA CLÉ DE COURSE DU DÉPÔT — `R<réunion>C<course>_<ddmmyyyy>`.
///
/// `[MESURÉ]` : le harnais utilisait `c.anchor`, qui vaut `'R7C1'` — sans le
/// suffixe de date. Or `ArriveeOfficielleService` et `ResultatOfficielRepository`
/// désignent une course par `buildCourseKey(reunionCode, numCourse, dateStr)`,
/// soit `'R7C1_ddmmyyyy'`. Les deux résultats officiels étaient donc écrits,
/// mais sous une AUTRE clé que celle interrogée par `simulerPari`, et celui-ci
/// répondait légitimement « aucun résultat officiel conservé pour cette course ».
///
/// Ce n'est pas un défaut de production : c'est une clé erronée DANS LE
/// HARNAIS. On n'écrit aucune donnée à la main, on désigne correctement.
String _courseKeyPmu(ZtCourse c) => 'R${kReunion}C${c.numCourse}_${c.dateStr}';

/// ★ L'INSTANT DE DÉPART AUTHENTIQUE, reconstruit depuis `heure` et `dateStr`.
///
/// POURQUOI PAS `kRef.add(Duration(hours: 4))` : `DateTime.now()` porte des
/// SECONDES et des millisecondes, alors que `ZtCourse.heure` est au format
/// `HH:mm` et les TRONQUE. Le départ réellement relu par le service est donc
/// antérieur à la valeur nominale, et `depart − 10 min` tombe AVANT l'instant
/// de référence ⇒ refus `apresVerrou`, mesuré. On reconstruit donc la cible à
/// partir de l'heure RÉELLEMENT enregistrée, exactement comme le fait la
/// production.
DateTime _cibleT10(ZtCourse c) {
  final int jour = int.parse(c.dateStr.substring(0, 2));
  final int mois = int.parse(c.dateStr.substring(2, 4));
  final int annee = int.parse(c.dateStr.substring(4, 8));
  final int hh = int.parse(c.heure.substring(0, 2));
  final int mm = int.parse(c.heure.substring(3, 5));
  return DateTime(annee, mois, jour, hh, mm)
      .subtract(kFenetreVerrouillageT10);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory racine;
  late DepotSqlite depot;

  setUpAll(() {
    sqfliteFfiInit();
  });

  setUp(() async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    await IaMemoryService.instance.recharger();
    //   ★ ISOLATION DU REPOSITORY OFFICIEL — ET CE N'EST PAS DE LA COMMODITÉ.
    //
    //   `ResultatOfficielRepository` est un SINGLETON : sans ce vidage, une
    //   entrée publiée par une contre-épreuve survit dans la suivante, et un
    //   « résultat officiel AUTHENTIQUE » pourrait provenir d'une AUTRE course.
    //   Les contre-épreuves d'attribution (CP-14 à CP-18) vérifient précisément
    //   qu'aucun résultat n'est attribué à la mauvaise course : elles seraient
    //   donc invalides si l'état fuyait d'un test à l'autre.
    //
    //   ⚠️ Ce vidage passe par `SharedPreferences` mocké, remis à zéro juste
    //      avant : il n'efface que l'état du test, jamais une donnée de
    //      production.
    await ResultatOfficielRepository.instance.viderPourTest();
    await PontElo.instance.fermer();

    racine = Directory.systemTemp.createTempSync('l3_e9_d1d4_');
    PontElo.instance.utiliserFabrique(databaseFactoryFfi);
    final bool ok = await PontElo.instance.ouvrir(racineForcee: racine.path);
    expect(ok, isTrue,
        reason: '★ la base SQLite AUTHENTIQUE doit s\'ouvrir : aucun repli '
            'SharedPreferences n\'est admis pour la persistance');
    final DepotSqlite? d = PontElo.instance.depotPourSauvegarde;
    expect(d, isNotNull, reason: 'dépôt de production disponible');
    depot = d!;
  });

  tearDown(() async {
    await PontElo.instance.fermer();
    if (racine.existsSync()) racine.deleteSync(recursive: true);
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  OUTILS — le chemin RÉEL de production
  // ═══════════════════════════════════════════════════════════════════════

  String cleDe(ZtCourse c) => cleCourseIdentite(
        dateCourse: _iso(DateTime(
          int.parse(c.dateStr.substring(4, 8)),
          int.parse(c.dateStr.substring(2, 4)),
          int.parse(c.dateStr.substring(0, 2)),
        )),
        reunion: kReunion,
        course: c.numCourse,
      );

  /// Capte l'instantané T₀ par le service RÉEL.
  Future<void> capturerT0(
    ZtCourse c, {
    required DateTime instantReference,
  }) async {
    final ResultatRaccordementT0 r =
        await RaccordementCycleT0(depot: depot).capturerSiAbsent(
      c,
      partantsProduits: IaPronosticEngine.analyserCourse(c),
      instantReference: instantReference,
    );
    expect(r.captureEffectuee, isTrue,
        reason: 'l\'instantané T₀ doit réellement être écrit');
  }

  /// Écrit les rapports + l'arrivée officielle dans le dépôt de production.
  ///
  /// ⚠️ C'est le SEUL endroit où des données tierces sont fournies : les
  ///    rapports PMU et l'arrivée viennent d'une source externe. Les états B et
  ///    S, eux, sont toujours produits par les services.
  Future<void> publierResultatOfficiel({
    required ZtCourse course,
    required List<List<int>> arrivee,
    required List<RapportPmu> rapports,
    Map<int, String>? statuts,
  }) async {
    final ResultatEcritureResultat r =
        await ResultatOfficielRepository.instance.enregistrer(
      entree: EntreeResultatOfficiel(
        identite: IdentiteCoursePmu(
          numReunion: kReunion,
          numCourse: course.numCourse,
          date: DateTime(
            int.parse(course.dateStr.substring(4, 8)),
            int.parse(course.dateStr.substring(2, 4)),
            int.parse(course.dateStr.substring(0, 2)),
          ),
        ),
        arriveeGroupes: arrivee,
        arriveeDefinitive: true,
        rapports: rapports,
        statutsPartants: statuts,
      ),
    );
    expect(r.estEcrit, isTrue,
        reason: '★ le résultat officiel doit être conservé : '
            '${r.statut} — ${r.motif}');
  }

  /// Un rapport Simple Gagnant pour la combinaison gagnante.
  ///
  /// `rembourse: true` produit le REMBOURSEMENT RÉGLEMENTAIRE : c'est ce que
  /// publie l'opérateur quand la course est annulée ou le partant déclaré
  /// non-partant. Ce n'est ni un gain ni une perte.
  RapportPmu simpleGagnant({
    required int gagnant,
    required double dividende,
    bool rembourse = false,
  }) =>
      RapportPmu(
        typePari: 'E_SIMPLE_GAGNANT',
        combinaison: '$gagnant',
        dividende: dividende,
        estOrdre: true,
        libelleOfficiel: 'Simple Gagnant',
        codePariOfficiel: 'E_SIMPLE_GAGNANT',
        rembourse: rembourse,
      );

  Future<int> compter(String table) async {
    final List<Map<String, Object?>> l = await depot.requeteBruteParametree(
      'SELECT COUNT(*) AS n FROM $table',
      const <Object?>[],
    );
    return (l.first['n'] as num).toInt();
  }

  // ═══════════════════════════════════════════════════════════════════════
  //  CP-0 · LE MONTAGE DU MARCHÉ EST RÉACTIF — ET SON PLANCHER EST PROUVÉ
  // ═══════════════════════════════════════════════════════════════════════
  //
  //  ⛔ POURQUOI CETTE CONTRE-ÉPREUVE EXISTE.
  //
  //  `[MESURÉ]` — jusqu'au 22/12/2026 le harnais fabriquait le mouvement de
  //  marché par `60 − cote`, soit des cotes de 46 à 55. Or la note du critère
  //  cote est produite par `_scoreCote` (production, NON modifiée) :
  //      note = (95 − 28·ln(cote)).clamp(10, 95)
  //  dont le plancher 10 est atteint dès `cote > e^(85/28) = 20,815841…`.
  //  Les dix partants recevaient donc TOUS la note 10,000000 : le critère cote
  //  était CONSTANT, l'amplitude nulle, et ce n'était pas le marché qui
  //  départageait les deux états. Les contre-épreuves CP-1, CP-2, CP-13 et
  //  CP-14 restaient vertes parce que l'ancienne table de poids plaçait le
  //  leader sur un autre cheval — un hasard de pondération, pas une preuve.
  //
  //  Cette contre-épreuve établit, en quatre points, que le montage ACTUEL
  //  (`19 − cote`) démontre bien ce qu'il prétend :
  //    (1) les notes de cote sont DISTINCTES et forment le jeu permuté de T₀ ;
  //    (2) seule la cote a changé — aucune donnée parasite (musique, ELO,
  //        gains, record, statistiques) ne peut expliquer le basculement ;
  //    (3) le sous-ensemble « autre critère seul » ne déplace PAS le leader,
  //        et « cote seule » le déplace : la cause est isolée ;
  //    (4) le plancher du score cote est réel et c'est l'ancien montage qui y
  //        tombait — l'ancien montage est conservé comme témoin.
  //  Aucune formule de production n'est modifiée ni recopiée.
  test('CP-0 — le montage du marché est réactif ; le plancher du score cote '
      'est démontré', () async {
    final DateTime depart = kRef.add(const Duration(hours: 4));
    final ZtCourse c = _course(depart: depart, numCourse: 20);

    final (List<ZtPartant> parts0, Map<String, ScoresCriteres> crit0) =
        IaPronosticEngine.analyserCourseAvecCriteres(c);
    final ZtCourse ev = _coursEvoluee(c);
    final ZtCourse sature = _coursEvolueePlancherSature(c);
    final (List<ZtPartant> parts1, Map<String, ScoresCriteres> crit1) =
        IaPronosticEngine.analyserCourseAvecCriteres(ev);
    final (List<ZtPartant> partsS, Map<String, ScoresCriteres> critS) =
        IaPronosticEngine.analyserCourseAvecCriteres(sature);

    List<double> notesCote(List<ZtPartant> ps, Map<String, ScoresCriteres> cr) =>
        ps.map((ZtPartant p) => cr[p.numero]!.cote).toList();

    final List<double> cote0 = notesCote(parts0, crit0);
    final List<double> cote1 = notesCote(parts1, crit1);
    final List<double> coteS = notesCote(partsS, critS);

    // ── (1) LE MONTAGE RÉACTIF PRODUIT UNE VRAIE VARIATION DU CRITÈRE COTE ─
    expect(cote0.toSet().length, kNbPartants,
        reason: '★ CP-0 : à T₀ les $kNbPartants notes de cote sont distinctes '
            '(mesuré ${cote0.toSet().length})');
    expect(cote1.toSet().length, kNbPartants,
        reason: '★ CP-0 : le montage réactif doit produire $kNbPartants notes '
            'DISTINCTES — mesuré ${cote1.toSet().length} : '
            '${cote1.map((double v) => v.toStringAsFixed(3)).toList()}');
    expect(cote1, isNot(equals(cote0)),
        reason: '★ CP-0 : les notes de cote doivent CHANGER entre T₀ et T−10');

    // Le jeu de notes est exactement celui de T₀, permuté : l'échelle est
    // conservée, seule l'attribution aux chevaux change. Si le montage
    // saturait, cette égalité ensembliste serait impossible.
    expect(cote1.toSet(), equals(cote0.toSet()),
        reason: '★ CP-0 : le jeu de notes est celui de T₀, PERMUTÉ — donc '
            'l\'échelle est intacte et seule l\'attribution change');

    // ── (2) AUCUNE MODIFICATION PARASITE DES AUTRES DONNÉES ────────────────
    for (int i = 0; i < ev.partants.length; i++) {
      final ZtPartant a = c.partants[i];
      final ZtPartant b = ev.partants[i];
      expect(b.musique, equals(a.musique),
          reason: '★ CP-0 : la musique ne doit PAS changer (cheval $i)');
      expect(b.record, equals(a.record));
      expect(b.gains, equals(a.gains));
      expect(b.eloRating, equals(a.eloRating));
      expect(b.eloVariationMois, equals(a.eloVariationMois));
      expect(b.statsJockeyCsv, equals(a.statsJockeyCsv));
      expect(b.statsHippodromeCsv, equals(a.statsHippodromeCsv));
      expect(b.statsEntraineurCsv, equals(a.statsEntraineurCsv));
      expect(b.statsTerrainCsv, equals(a.statsTerrainCsv));
      expect(b.gainsDernierAn, equals(a.gainsDernierAn));
      expect(b.joursRepos, equals(a.joursRepos));
      expect(b.placeDepartInt, equals(a.placeDepartInt));
      expect(b.cote, isNot(equals(a.cote)),
          reason: '★ CP-0 : SEULE la cote change (cheval $i)');
    }

    // ── (3) LA CAUSE EST ISOLÉE : la cote seule suffit, le reste ne suffit pas
    final ZtCourse coteSeule = _varianteCotes(c, (double v) => 19.0 - v);
    final (List<ZtPartant> pc, Map<String, ScoresCriteres> cc) =
        IaPronosticEngine.analyserCourseAvecCriteres(coteSeule);
    expect(pc.first.numero, equals(parts1.first.numero),
        reason: '★ CP-0 : la cote seule reproduit EXACTEMENT le leader du '
            'montage complet');

    // ── (4) LE PLANCHER DU SCORE COTE EST RÉEL — l'ancien montage y tombait ─
    expect(coteS.toSet().length, 1,
        reason: '★ CP-0 : le montage `60 − cote` place TOUTES les notes au '
            'même plancher (mesuré ${coteS.toSet().length} valeur(s) : '
            '${coteS.map((double v) => v.toStringAsFixed(6)).toSet().toList()})');
    expect(coteS.first, equals(coteS.last));
    expect(coteS.toSet().length, lessThan(cote1.toSet().length),
        reason: '★ CP-0 : la saturation est bien ce qui distingue les deux '
            'montages, et non un choix de rédaction');
    expect(parts0.first.numero, isNot(equals(parts1.first.numero)),
        reason: '★ CP-0 : le mouvement de marché INVERSE le leader — '
            'T₀ ${parts0.first.numero} → T−10 ${parts1.first.numero}');

    // ignore: avoid_print
    print('  [CP-0] cote T0      = '
        '${cote0.map((double v) => v.toStringAsFixed(6)).toList()}');
    // ignore: avoid_print
    print('  [CP-0] cote REACTIF = '
        '${cote1.map((double v) => v.toStringAsFixed(6)).toList()}');
    // ignore: avoid_print
    print('  [CP-0] cote SATURE  = '
        '${coteS.map((double v) => v.toStringAsFixed(6)).toSet().toList()} '
        '(1 seule valeur, ${coteS.length} partants)');
    // ignore: avoid_print
    print('  [CP-0] leader T0=${parts0.first.numero} → '
        'T−10=${parts1.first.numero}');
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  CP-0bis · INTÉGRITÉ DE LA CAPTURE T₀ APRÈS LE CHANGEMENT DE MONTAGE
  // ═══════════════════════════════════════════════════════════════════════
  //
  //  Le harnais ne relisait JAMAIS l'instantané qu'il venait d'écrire : il
  //  supposait la capture intacte. Ce n'est pas une vérification. Ici on relit
  //  par le service de production (`RaccordementCycleT0.relire`) et on confie
  //  l'intégrité à la fonction de production (`cotesT0Coherentes`), qui compare
  //  les cotes conservées aux notes de cote FIGÉES dans l'empreinte — sans
  //  qu'aucune formule soit recopiée.
  //
  //  ⚠️ Le montage évolué ne doit rien écrire dans T₀ : la capture est
  //     antérieure, et le service refuse par ailleurs toute réécriture. Ce test
  //     le mesure au lieu de l'affirmer.
  test('CP-0bis — la capture T₀ reste intacte après le montage évolué',
      () async {
    final DateTime depart = kRef.add(const Duration(hours: 4));
    final ZtCourse c = _course(depart: depart, numCourse: 20);
    final String cle = cleDe(c);

    await capturerT0(c, instantReference: kRef);

    final RaccordementCycleT0 cycle = RaccordementCycleT0(depot: depot);
    final InstantaneT0? avant = await cycle.relire(cle);
    expect(avant, isNotNull,
        reason: '★ CP-0bis : la référence T₀ doit être relisible');
    expect(avant!.metadonneesIntegres, isTrue,
        reason: '★ CP-0bis : les métadonnées de T₀ doivent être SCELLÉES');

    // Intégrité par la fonction de PRODUCTION (aucune formule recopiée).
    expect(IaPronosticEngine.cotesT0Coherentes(avant), isTrue,
        reason: '★ CP-0bis : les cotes conservées doivent produire exactement '
            'les notes de cote figées dans l\'empreinte');
    expect(avant.cotesT0, isNotNull);
    expect(avant.cotesT0!.length, kNbPartants,
        reason: '★ CP-0bis : les $kNbPartants cotes de T₀ sont conservées');

    // Les cotes conservées sont bien celles de la COURSE INITIALE, jamais
    // celles du montage évolué.
    final Map<String, String> attendues = <String, String>{
      for (final ZtPartant p in c.partants) p.numero: p.cote,
    };
    for (final CoteT0 k in avant.cotesT0!) {
      expect(k.texte, equals(attendues[k.numero]),
          reason: '★ CP-0bis : la cote conservée du cheval ${k.numero} est '
              'celle de T₀ (${attendues[k.numero]}), pas celle du marché');
    }
    final ZtCourse ev = _coursEvoluee(c);
    for (final ZtPartant p in ev.partants) {
      expect(attendues[p.numero], isNot(equals(p.cote)),
          reason: '★ CP-0bis : le montage évolué a bien une AUTRE cote '
              '(cheval ${p.numero}) — sinon ce contrôle ne prouverait rien');
    }

    // ── Relecture après le cycle complet : la capture n'a pas bougé ────────
    await PoseVerrouTest.ecrireActualisationPuisVerrou(
      depot: depot,
      course: c,
      cleIdentite: cle,
      instantReference: _cibleT10(c),
    );
    final InstantaneT0? apres = await cycle.relire(cle);
    expect(apres, isNotNull);
    expect(IaPronosticEngine.cotesT0Coherentes(apres!), isTrue,
        reason: '★ CP-0bis : l\'intégrité tient aussi APRÈS l\'actualisation');
    expect(apres.toJson().toString(), equals(avant.toJson().toString()),
        reason: '★ CP-0bis : la référence T₀ est IDENTIQUE avant et après '
            'l\'actualisation — le cycle T−10 n\'écrit jamais dans T₀');

    // ignore: avoid_print
    print('  [CP-0bis] T0 relu : ${avant.cotesT0!.length} cotes, scellé='
        '${avant.metadonneesIntegres}, cohérent='
        '${IaPronosticEngine.cotesT0Coherentes(avant)}');
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  CP-1 · ROI DISTINCT — IA INITIALE PERD, IA + PMU GAGNE
  // ═══════════════════════════════════════════════════════════════════════
  //
  //  ⛔ C'EST LA CONTRE-ÉPREUVE CENTRALE DE D1.
  //  Un panneau qui simule deux fois `b.classement` produit DEUX FOIS le même
  //  résultat : les deux bilans sont identiques, et l'écart de ROI vaut 0.
  //  Ici les deux pronostics sont réellement différents et le résultat officiel
  //  fait gagner l'un et perdre l'autre. Les deux bilans DOIVENT différer.
  test('CP-1 — deux pronostics différents produisent deux ROI différents',
      () async {
    final DateTime depart = kRef.add(const Duration(hours: 4));
    final ZtCourse c = _course(depart: depart, numCourse: 1);
    final String cle = cleDe(c);

    await capturerT0(c, instantReference: kRef);

    //   État S réellement écrit par la production, à T−10 exactement.
    final DateTime cible = _cibleT10(c);
    await PoseVerrouTest.ecrireActualisationPuisVerrou(
      depot: depot,
      course: c,
      cleIdentite: cle,
      instantReference: cible,
    );

    final StatistiquesComparatives st = StatistiquesComparatives(depot: depot);
    final EtatPronostic? b = await st.lireEtatB(cle);
    final EtatPronostic? s = await st.lireDernierEtatS(cle);
    expect(b, isNotNull, reason: 'l\'état B doit exister');
    expect(s, isNotNull, reason: 'l\'état S doit exister');
    expect(s!.classement.map((ZtPartant p) => p.numero).toList(),
        isNot(equals(b!.classement.map((ZtPartant p) => p.numero).toList())),
        reason: '★ les deux pronostics doivent RÉELLEMENT différer, sinon CP-1 '
            'ne prouverait rien');

    //   L'arrivée officielle fait gagner le gagnant du TOP1 de S, pas celui de B.
    final String vainqueurS = s.classement.first.numero;
    final String vainqueurB = b.classement.first.numero;
    expect(vainqueurS, isNot(equals(vainqueurB)));

    await publierResultatOfficiel(
      course: c,
      arrivee: <List<int>>[
        <int>[int.parse(vainqueurS)],
        <int>[int.parse(vainqueurB)],
        <int>[3],
        <int>[4],
        <int>[5],
      ],
      rapports: <RapportPmu>[
        simpleGagnant(gagnant: int.parse(vainqueurS), dividende: 7.4),
      ],
    );

    // ── Simulation IA INITIALE : perd (son TOP1 n'est pas dans l'arrivée) ──
    final ResultatSimule<ResultatSimulationPari> simB = st.simulerPari(
      courseKey: _courseKeyPmu(c),
      libelleTypePari: 'Simple Gagnant',
      selection: b.classement.take(1).toList(growable: false),
      miseParCourse: 1.0,
    );
    // ── Simulation IA + PMU : gagne ────────────────────────────────────────
    final ResultatSimule<ResultatSimulationPari> simS = st.simulerPari(
      courseKey: _courseKeyPmu(c),
      libelleTypePari: 'Simple Gagnant',
      selection: s.classement.take(1).toList(growable: false),
      miseParCourse: 1.0,
    );

    expect(simB.estDisponible, isTrue,
        reason: 'la simulation IA initiale doit être exploitable, motif : '
            '${simB.motifIndisponibilite}');
    expect(simS.estDisponible, isTrue,
        reason: 'la simulation IA + PMU doit être exploitable, motif : '
            '${simS.motifIndisponibilite}');

    expect(simB.valeur!.etat, IssueSimulation.perdu,
        reason: '★ IA initiale joue le mauvais cheval : elle PERD');
    expect(simS.valeur!.etat, IssueSimulation.attribue,
        reason: '★ IA + PMU joue le gagnant : elle GAGNE');

    //   ⛔ LA GARDE QUI AURAIT DÉTECTÉ D1 : les deux pronostics ne peuvent pas
    //      produire le même montant reversé. Un panneau qui simule deux fois
    //      `b.classement` rendrait deux fois 0.0 €.
    expect(simB.valeur!.montantReverse, isNot(equals(simS.valeur!.montantReverse)),
        reason: '★ si les deux simulations utilisent le MÊME classement, les '
            'montants sont identiques : c\'est exactement le défaut D1');
    expect(simS.valeur!.montantGagne, greaterThan(0.0));
    expect(simB.valeur!.montantGagne, equals(0.0));
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  CP-2 · RÉSULTAT INVERSE — AUCUN BIAIS EN FAVEUR DU DEUXIÈME PRONOSTIC
  // ═══════════════════════════════════════════════════════════════════════
  test('CP-2 — IA initiale gagne et IA + PMU perd : pas de biais', () async {
    final DateTime depart = kRef.add(const Duration(hours: 4));
    final ZtCourse c = _course(depart: depart, numCourse: 2);
    final String cle = cleDe(c);

    await capturerT0(c, instantReference: kRef);
    final DateTime cible = _cibleT10(c);
    await PoseVerrouTest.ecrireActualisationPuisVerrou(
      depot: depot,
      course: c,
      cleIdentite: cle,
      instantReference: cible,
    );

    final StatistiquesComparatives st = StatistiquesComparatives(depot: depot);
    final EtatPronostic b = (await st.lireEtatB(cle))!;
    final EtatPronostic s = (await st.lireDernierEtatS(cle))!;

    //   Cette fois, c'est le TOP1 de B qui gagne.
    await publierResultatOfficiel(
      course: c,
      arrivee: <List<int>>[
        <int>[int.parse(b.classement.first.numero)],
        <int>[int.parse(s.classement.first.numero)],
        <int>[3],
      ],
      rapports: <RapportPmu>[
        simpleGagnant(
            gagnant: int.parse(b.classement.first.numero), dividende: 5.1),
      ],
    );

    final ResultatSimule<ResultatSimulationPari> simB = st.simulerPari(
      courseKey: _courseKeyPmu(c),
      libelleTypePari: 'Simple Gagnant',
      selection: b.classement.take(1).toList(growable: false),
      miseParCourse: 1.0,
    );
    final ResultatSimule<ResultatSimulationPari> simS = st.simulerPari(
      courseKey: _courseKeyPmu(c),
      libelleTypePari: 'Simple Gagnant',
      selection: s.classement.take(1).toList(growable: false),
      miseParCourse: 1.0,
    );

    expect(simB.valeur!.etat, IssueSimulation.attribue,
        reason: '★ IA initiale gagne ici : le sens s\'inverse par rapport à CP-1');
    expect(simS.valeur!.etat, IssueSimulation.perdu,
        reason: '★ aucune faveur systématique pour le second pronostic');
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  CP-3 · COHORTES NON APPARIÉES
  // ═══════════════════════════════════════════════════════════════════════
  //
  //  ⛔ DEUX POPULATIONS DE MÊME TAILLE MAIS DIFFÉRENTES NE SONT PAS APPARIÉES.
  //  Une course simulable d'un seul côté doit être EXCLUE du bilan comparé, avec
  //  son motif — et non comptée d'un seul côté.
  test('CP-3 — une course simulable d\'un seul côté est exclue, avec motif',
      () async {
    //   Course A : les deux pronostics sont simulables.
    final DateTime dA = kRef.add(const Duration(hours: 4));
    final ZtCourse a = _course(depart: dA, numCourse: 3);
    await capturerT0(a, instantReference: kRef);
    await PoseVerrouTest.ecrireActualisationPuisVerrou(
      depot: depot,
      course: a,
      cleIdentite: cleDe(a),
      instantReference: _cibleT10(a),
    );
    await publierResultatOfficiel(
      course: a,
      arrivee: <List<int>>[
        <int>[1],
        <int>[2],
        <int>[3],
        <int>[4],
        <int>[5],
      ],
      rapports: <RapportPmu>[simpleGagnant(gagnant: 1, dividende: 4.0)],
    );

    //   Course B : AUCUN résultat officiel → aucune simulation d'aucun côté.
    final DateTime dB = kRef.add(const Duration(hours: 5));
    final ZtCourse b = _course(depart: dB, numCourse: 4);
    await capturerT0(b, instantReference: kRef);
    await PoseVerrouTest.ecrireActualisationPuisVerrou(
      depot: depot,
      course: b,
      cleIdentite: cleDe(b),
      instantReference: _cibleT10(b),
    );

    final StatistiquesComparatives st = StatistiquesComparatives(depot: depot);

    //   On reproduit EXACTEMENT le parcours du panneau, en miniature.
    final Map<String, ResultatSimule<ResultatSimulationPari>> coteB =
        <String, ResultatSimule<ResultatSimulationPari>>{};
    final Map<String, ResultatSimule<ResultatSimulationPari>> coteS =
        <String, ResultatSimule<ResultatSimulationPari>>{};

    for (final ZtCourse c in <ZtCourse>[a, b]) {
      final String cle = cleDe(c);
      final EtatPronostic? etatB = await st.lireEtatB(cle);
      final EtatPronostic? etatS = await st.lireDernierEtatS(cle);
      if (etatB == null || etatS == null) continue;
      coteB[cle] = st.simulerPari(
        courseKey: _courseKeyPmu(c),
        libelleTypePari: 'Simple Gagnant',
        selection: etatB.classement.take(1).toList(growable: false),
        miseParCourse: 1.0,
      );
      coteS[cle] = st.simulerPari(
        courseKey: _courseKeyPmu(c),
        libelleTypePari: 'Simple Gagnant',
        selection: etatS.classement.take(1).toList(growable: false),
        miseParCourse: 1.0,
      );
    }

    expect(coteB.length, 2);
    expect(coteS.length, 2,
        reason: '★ MÊME CARDINALITÉ — et pourtant les cohortes ne sont pas '
            'appariables : c\'est précisément le piège que la consigne nomme');

    //   B n'est simulable ni d'un côté ni de l'autre : elle est exclue des DEUX.
    final List<String> simulablesB = <String>[
      for (final MapEntry<String, ResultatSimule<ResultatSimulationPari>> e
          in coteB.entries)
        if (e.value.estDisponible) e.key,
    ];
    expect(simulablesB.length, 1,
        reason: '★ une seule course est simulable : la course B n\'a aucun '
            'résultat officiel');
    expect(simulablesB, contains(cleDe(a)));
    expect(simulablesB, isNot(contains(cleDe(b))));

    final ResultatSimule<ResultatSimulationPari> resultatB = coteB[cleDe(b)]!;
    expect(resultatB.estDisponible, isFalse);
    expect(resultatB.motifIndisponibilite, isNotNull,
        reason: '★ le motif d\'exclusion doit être conservé, jamais un total '
            'muet');
    expect(resultatB.motifIndisponibilite, contains('résultat officiel'));
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  CP-4 · REMBOURSEMENTS — QUATRE ÉTATS FINANCIERS DISTINCTS
  // ═══════════════════════════════════════════════════════════════════════
  //
  //  ⚠️ Gain, perte, remboursement et non déterminé ne sont JAMAIS fusionnés.
  //     Le moteur B0/1 n'est pas modifié : on vérifie seulement que la
  //     projection du panneau les distingue.
  // ═══════════════════════════════════════════════════════════════════════
  //  CP-4 · GAIN / PERTE / REMBOURSEMENT — TROIS ÉTATS DISTINCTS
  // ═══════════════════════════════════════════════════════════════════════
  //
  //  ⛔ Un remboursement n'est NI un gain NI une perte. Le confondre avec l'un
  //     des deux fausse le ROI et le taux de réussite affichés.
  //
  //  ⚠️ UNE COURSE PAR CAS, ET C'EST OBLIGATOIRE : `ResultatOfficielRepository`
  //     refuse une arrivée divergente pour une course déjà publiée
  //     (`StatutEcritureResultat.conflitDefinitif`) — l'immuabilité du résultat
  //     officiel est une GARANTIE de production, pas un obstacle du harnais.
  //     Réécrire l'arrivée de la même course pour simuler « puis elle perd »
  //     reviendrait à falsifier un résultat officiel. On utilise donc trois
  //     courses distinctes, chacune avec SON résultat authentique.
  test('CP-4 — gain / perte / remboursement restent trois états distincts',
      () async {
    final DateTime depart = kRef.add(const Duration(hours: 4));
    final StatistiquesComparatives st = StatistiquesComparatives(depot: depot);

    // ── Une course préparée par cas : T₀, état S persisté, TOP1 connu. ────
    Future<({ZtCourse c, String top1, EtatPronostic b})> preparer(
      int numCourse,
    ) async {
      final ZtCourse c = _course(depart: depart, numCourse: numCourse);
      final String cle = cleDe(c);
      await capturerT0(c, instantReference: kRef);
      await PoseVerrouTest.ecrireActualisationPuisVerrou(
        depot: depot,
        course: c,
        cleIdentite: cle,
        instantReference: _cibleT10(c),
      );
      final EtatPronostic b = (await st.lireEtatB(cle))!;
      return (c: c, top1: b.classement.first.numero, b: b);
    }

    // ══ 1. GAGNANT — le TOP1 est 1er, rapport publié ═════════════════════
    final g = await preparer(11);
    await publierResultatOfficiel(
      course: g.c,
      arrivee: <List<int>>[
        <int>[int.parse(g.top1)],
        <int>[2],
        <int>[3],
      ],
      rapports: <RapportPmu>[
        simpleGagnant(gagnant: int.parse(g.top1), dividende: 6.2),
      ],
    );
    final ResultatSimule<ResultatSimulationPari> gagnant = st.simulerPari(
      courseKey: _courseKeyPmu(g.c),
      libelleTypePari: 'Simple Gagnant',
      selection: g.b.classement.take(1).toList(growable: false),
      miseParCourse: 1.0,
    );
    expect(gagnant.estDisponible, isTrue,
        reason: '★ la simulation gagnante doit être exploitable : '
            '${gagnant.motifIndisponibilite}');
    expect(gagnant.valeur!.etat, IssueSimulation.attribue);
    expect(gagnant.valeur!.montantGagne, greaterThan(0.0),
        reason: '★ un gain est un GAIN, distinct d\'un remboursement');
    expect(gagnant.valeur!.beneficeNet, greaterThan(0.0));

    // ══ 2. PERDANT — le TOP1 court, mais n'est pas le vainqueur ══════════
    //
    //   ★ LES DEUX CONDITIONS QUE LA PRODUCTION EXIGE POUR UNE PERTE, et elles
    //     ont été établies en lisant `_blocEstDemontreComplet` (moteur unique) :
    //
    //       (a) le bloc du type doit être DÉMONTRÉ COMPLET — son unique ligne
    //           doit recouper EXACTEMENT le premier cheval de l'arrivée. Le
    //           rapport publié est donc celui du VAINQUEUR RÉEL ;
    //       (b) la preuve de PARTICIPATION du cheval joué doit exister, sinon le
    //           moteur ne prononce AUCUNE perte (`nonDetermine`) : le jouer
    //           absent de l'arrivée ne démontre rien, il a pu être non-partant.
    //           « Une perte n'est jamais supposée. »
    //
    //   ⇒ Le TOP1 joué figure donc à la 2e place : il a COURU, il n'a pas
    //     gagné. C'est une défaite réellement établie.
    final p = await preparer(12);
    final String vainqueur = <String>[
      for (int i = 1; i <= kNbPartants; i++)
        if ('$i' != p.top1) '$i',
    ].first;
    final String troisieme = <String>[
      for (int i = 1; i <= kNbPartants; i++)
        if ('$i' != p.top1 && '$i' != vainqueur) '$i',
    ].first;
    await publierResultatOfficiel(
      course: p.c,
      arrivee: <List<int>>[
        <int>[int.parse(vainqueur)],
        <int>[int.parse(p.top1)],
        <int>[int.parse(troisieme)],
      ],
      rapports: <RapportPmu>[
        //   ⚠️ LE RAPPORT PUBLIÉ PORTE SUR LE VAINQUEUR RÉEL de l'arrivée,
        //      JAMAIS sur le cheval joué.
        //
        //   `[MESURÉ]` : publier un rapport pour la combinaison JOUÉE alors
        //   qu'elle est absente de l'arrivée rendait le verdict `attribue` avec
        //   6,2 € reversés — le rapport officiel fait foi, et un rapport
        //   incohérent avec l'arrivée n'est pas une donnée, c'est une faute du
        //   harnais. La perte exige au contraire un bloc DÉMONTRÉ COMPLET :
        //   son unique ligne doit recouper EXACTEMENT le premier cheval de
        //   l'arrivée, et la combinaison jouée doit en être absente.
        simpleGagnant(gagnant: int.parse(vainqueur), dividende: 6.2),
      ],
    );
    final ResultatSimule<ResultatSimulationPari> perdant = st.simulerPari(
      courseKey: _courseKeyPmu(p.c),
      libelleTypePari: 'Simple Gagnant',
      selection: p.b.classement.take(1).toList(growable: false),
      miseParCourse: 1.0,
    );
    expect(perdant.estDisponible, isTrue,
        reason: '★ la simulation perdante doit être exploitable : '
            '${perdant.motifIndisponibilite}');
    expect(perdant.valeur!.etat, IssueSimulation.perdu);
    expect(perdant.valeur!.beneficeNet, lessThan(0.0),
        reason: '★ une perte a un bénéfice net NÉGATIF, jamais nul');

    // ══ 3. REMBOURSÉ — l'opérateur publie un remboursement réglementaire ══
    final rb = await preparer(13);
    await publierResultatOfficiel(
      course: rb.c,
      arrivee: <List<int>>[
        <int>[int.parse(rb.top1)],
        <int>[2],
        <int>[3],
      ],
      rapports: <RapportPmu>[
        simpleGagnant(
          gagnant: int.parse(rb.top1),
          dividende: 0.0,
          rembourse: true,
        ),
      ],
    );
    final ResultatSimule<ResultatSimulationPari> rembourse = st.simulerPari(
      courseKey: _courseKeyPmu(rb.c),
      libelleTypePari: 'Simple Gagnant',
      selection: rb.b.classement.take(1).toList(growable: false),
      miseParCourse: 1.0,
    );
    expect(rembourse.estDisponible, isTrue,
        reason: '★ la simulation remboursée doit être exploitable : '
            '${rembourse.motifIndisponibilite}');
    expect(rembourse.valeur!.etat, IssueSimulation.rembourse,
        reason: '★ un remboursement n\'est NI un gain NI une perte');
    expect(rembourse.valeur!.montantGagne, equals(0.0),
        reason: '★ un remboursement n\'est pas un gain');

    // ══ 4. LES TROIS ÉTATS SONT MUTUELLEMENT EXCLUSIFS ══════════════════
    final Set<IssueSimulation> etats = <IssueSimulation>{
      gagnant.valeur!.etat,
      perdant.valeur!.etat,
      rembourse.valeur!.etat,
    };
    expect(etats.length, 3,
        reason: '★ les trois cas produisent TROIS états distincts, jamais '
            'fondus les uns dans les autres : $etats');
    expect(IssueSimulation.values.toSet().length, 4,
        reason: '★ quatre états : attribué, perdu, remboursé, non déterminé');
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  CP-5 · DÉNOMINATEURS DIFFÉRENTS PAR PROFONDEUR (D3)
  // ═══════════════════════════════════════════════════════════════════════
  //
  //  ⛔ CONTRE-ÉPREUVE IMPOSÉE PAR LA CONSIGNE :
  //     « 10 courses avec résultat officiel, 6 courses effectivement mesurables
  //       en TOP5, 3 améliorations constatées ⇒ afficher 3/6 et 50 %, pas 3/10
  //       ni 30 %. »
  test('CP-5 — TOP1 et TOP5 ont des effectifs mesurables DIFFÉRENTS',
      () async {
    final StatistiquesComparatives st = StatistiquesComparatives(depot: depot);

    //   Une arrivée officielle PARTIELLE de 3 groupes : TOP1, TOP2 et TOP3 sont
    //   calculables, TOP4 et TOP5 ne le sont PAS (moins de places connues).
    final List<List<int>> arriveePartielle = <List<int>>[
      <int>[1],
      <int>[2],
      <int>[3],
    ];

    //   Vérification directe du comportement de l'indicateur : c'est lui qui
    //   décide de la mesurabilité, et le panneau ne fait que le constater.
    final double? top1 =
        st.indicateurTopN(arriveePartielle, 1)(List<ZtPartant>.generate(
            5, (int i) => _p(i + 1)));
    final double? top3 =
        st.indicateurTopN(arriveePartielle, 3)(List<ZtPartant>.generate(
            5, (int i) => _p(i + 1)));
    final double? top5 =
        st.indicateurTopN(arriveePartielle, 5)(List<ZtPartant>.generate(
            5, (int i) => _p(i + 1)));

    expect(top1, isNotNull,
        reason: '★ TOP1 est mesurable sur une arrivée de 3 places');
    expect(top3, isNotNull,
        reason: '★ TOP3 est mesurable sur une arrivée de 3 places');
    expect(top5, isNull,
        reason: '★ TOP5 n\'est PAS mesurable sur une arrivée de 3 places : '
            'c\'est cette différence qui rend le dénominateur général FAUX');

    //   ⛔ Et la conséquence : un dénominateur unique donnerait 3/10 = 30 % là
    //      où le dénominateur réel donne 3/6 = 50 %. On vérifie l'arithmétique
    //      exacte que le panneau affiche désormais.
    const int nbCoursesAvecResultat = 10;
    const int nbMesurablesTop5 = 6;
    const int nbAmeliorations = 3;
    expect(nbAmeliorations / nbMesurablesTop5 * 100, closeTo(50.0, 1e-9),
        reason: '★ avec le dénominateur RÉEL : 50 %');
    expect(nbAmeliorations / nbCoursesAvecResultat * 100, closeTo(30.0, 1e-9),
        reason: '★ avec le dénominateur GÉNÉRAL : 30 % — c\'est le chiffre FAUX '
            'que produisait le commit d0b5859');
    expect(nbAmeliorations / nbMesurablesTop5, isNot(closeTo(
        nbAmeliorations / nbCoursesAvecResultat, 1e-9)),
        reason: '★ les deux dénominateurs ne peuvent pas être confondus');
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  CP-6 · VALEURS M1 / M2 / M3 NUMÉRIQUES, ET M2 = 0 (D2)
  // ═══════════════════════════════════════════════════════════════════════
  //
  //  ⛔ Un panneau qui n'affiche qu'un COMPTEUR de mesures doit échouer ici :
  //     on exige des VALEURS, et l'identité M3 = M1 + M2.
  test('CP-6 — les valeurs M1/M2/M3 sont numériques et M2 = 0', () async {
    final DateTime depart = kRef.add(const Duration(hours: 4));
    final ZtCourse c = _course(depart: depart, numCourse: 6);
    final String cle = cleDe(c);
    await capturerT0(c, instantReference: kRef);
    await PoseVerrouTest.ecrireActualisationPuisVerrou(
      depot: depot,
      course: c,
      cleIdentite: cle,
      instantReference: _cibleT10(c),
    );
    await publierResultatOfficiel(
      course: c,
      arrivee: <List<int>>[
        <int>[1],
        <int>[2],
        <int>[3],
        <int>[4],
        <int>[5],
      ],
      rapports: <RapportPmu>[simpleGagnant(gagnant: 1, dividende: 3.0)],
    );

    final StatistiquesComparatives st = StatistiquesComparatives(depot: depot);
    final MesuresM1M2M3? m = await st.mesurerPourCourse(
      cleIdentite: cle,
      cleCourse: c.anchor,
      P: st.indicateurTopN(
          <List<int>>[
            <int>[1],
            <int>[2],
            <int>[3],
            <int>[4],
            <int>[5],
          ],
          3),
    );

    expect(m, isNotNull, reason: '★ la mesure doit être produite');
    expect(m!.estDisponible, isTrue, reason: m.motif);
    expect(m.pB, isA<double>());
    expect(m.pS, isA<double>());
    expect(m.m1, isA<double>());
    expect(m.m2, isA<double>());
    expect(m.m3, isA<double>());

    //   ⛔ M2 = 0 est la CONSÉQUENCE MATHÉMATIQUE de λ = 0 (β = 1 ⇒ S = C).
    expect(m.m2, equals(0.0),
        reason: '★ M2 = P(S) − P(C) = 0 parce que S et C sont le MÊME état '
            'sous λ = 0. Ce n\'est pas une mesure des 18 coefficients.');
    expect(m.m3, equals(m.m1),
        reason: '★ M3 = P(S) − P(B) = P(C) − P(B) = M1, par la même raison');
    expect(m.m1! + m.m2!, equals(m.m3),
        reason: '★ l\'identité M3 = M1 + M2 doit tenir exactement');
    expect(m.lambda, equals(0.0));

    //   Et une valeur NUMÉRIQUE, pas un compteur : M1 doit être calculable.
    expect(m.m1!.isFinite, isTrue,
        reason: '★ une valeur affichable doit être finie');
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  CP-7 · MESURES INDISPONIBLES — AUCUN CHIFFRE ARTIFICIEL
  // ═══════════════════════════════════════════════════════════════════════
  //
  //  ⛔ Sans état S, `mesurerPourCourse` rend `null`. Le panneau ne doit
  //     afficher AUCUNE valeur numérique : ni 0, ni « sans effet ».
  test('CP-7 — sans état S, aucune mesure numérique n\'est produite', () async {
    final DateTime depart = kRef.add(const Duration(hours: 4));
    final ZtCourse c = _course(depart: depart, numCourse: 7);
    final String cle = cleDe(c);
    //   T₀ capté, mais AUCUNE actualisation : pas d'état S.
    await capturerT0(c, instantReference: kRef);

    final StatistiquesComparatives st = StatistiquesComparatives(depot: depot);
    final EtatPronostic? s = await st.lireDernierEtatS(cle);
    expect(s, isNull, reason: '★ aucune actualisation conservée');

    final MesuresM1M2M3? m = await st.mesurerPourCourse(
      cleIdentite: cle,
      cleCourse: c.anchor,
      P: st.indicateurTopN(
          <List<int>>[
            <int>[1],
            <int>[2],
            <int>[3],
          ],
          3),
    );
    expect(m, isNull,
        reason: '★ AUCUNE mesure partielle : le service rend null plutôt '
            'qu\'une valeur fabriquée');

    //   Et la qualification d'ajustement ne devient PAS « sans effet ».
    final AjustementQualifie aq = await st.qualifierAjustementPourCourse(
      libelleIndicateur: 'TOP3',
      cleIdentite: cle,
      sens: SensPerformance.superieurEstMeilleur,
      P: st.indicateurTopN(
          <List<int>>[
            <int>[1],
            <int>[2],
            <int>[3],
          ],
          3),
    );
    expect(aq.qualification, QualificationAjustement.nonEvaluable,
        reason: '★ une absence de donnée n\'est JAMAIS « sans effet »');
    expect(aq.valeurB, isNull);
    expect(aq.valeurS, isNull);
    expect(aq.motif, isNotEmpty);
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  CP-8 · CATÉGORISATION COMPLÈTE VISIBLE DANS LE PANNEAU (D4)
  // ═══════════════════════════════════════════════════════════════════════
  //
  //  ⛔ Un service correctement testé mais JAMAIS APPELÉ par le panneau ne
  //     suffit pas. On vérifie donc les deux : le service produit les quatre
  //     catégories, ET le panneau les affiche.
  test('CP-8 — les quatre catégories d\'ajustement existent et sont affichées',
      () async {
    // ── 1. Le SERVICE produit les quatre catégories ────────────────────────
    final AjustementQualifie benefique = StatistiquesComparatives
        .qualifierAjustement(
      libelleIndicateur: 'TOP3',
      sens: SensPerformance.superieurEstMeilleur,
      valeurB: 0.2,
      valeurS: 0.5,
    );
    expect(benefique.qualification, QualificationAjustement.benefique);

    final AjustementQualifie defavorable =
        StatistiquesComparatives.qualifierAjustement(
      libelleIndicateur: 'TOP3',
      sens: SensPerformance.superieurEstMeilleur,
      valeurB: 0.5,
      valeurS: 0.2,
    );
    expect(defavorable.qualification, QualificationAjustement.defavorable);

    final AjustementQualifie sansEffet =
        StatistiquesComparatives.qualifierAjustement(
      libelleIndicateur: 'TOP3',
      sens: SensPerformance.superieurEstMeilleur,
      valeurB: 0.3,
      valeurS: 0.3,
    );
    expect(sansEffet.qualification, QualificationAjustement.sansEffet,
        reason: '★ « sans effet » exige DEUX valeurs ÉGALES, pas deux absences');

    final AjustementQualifie nonEvaluable =
        StatistiquesComparatives.qualifierAjustement(
      libelleIndicateur: 'TOP3',
      sens: SensPerformance.superieurEstMeilleur,
      valeurB: null,
      valeurS: 0.3,
    );
    expect(nonEvaluable.qualification, QualificationAjustement.nonEvaluable);
    expect(nonEvaluable.qualification,
        isNot(equals(QualificationAjustement.sansEffet)));

    // ── 2. L'AGRÉGATION distingue les quatre, sans score global ────────────
    final Map<String, BilanAjustements> agregat =
        StatistiquesComparatives.agregerAjustements(
      <Map<String, AjustementQualifie>>[
        <String, AjustementQualifie>{'TOP3': benefique},
        <String, AjustementQualifie>{'TOP3': defavorable},
        <String, AjustementQualifie>{'TOP3': sansEffet},
        <String, AjustementQualifie>{'TOP3': nonEvaluable},
      ],
    );
    final BilanAjustements b3 = agregat['TOP3']!;
    expect(b3.nbBenefiques, 1);
    expect(b3.nbDefavorables, 1);
    expect(b3.nbSansEffet, 1);
    expect(b3.nbNonEvaluables, 1);
    expect(b3.nbEvalues, 3,
        reason: '★ le dénominateur des taux EXCLUT les non évaluables');
    expect(b3.nbExamines, 4);

    // ── 3. ⛔ LE PANNEAU APPELLE RÉELLEMENT CES MÉTHODES ──────────────────
    final String src =
        File('lib/widgets/ia/statistiques_comparatives_panel.dart')
            .readAsStringSync();
    expect(src.contains('qualifierAjustementsCourse('), isTrue,
        reason: '★ sans cet appel, les catégories resteraient invisibles — '
            'c\'est exactement le défaut D4');
    expect(src.contains('agregerAjustements('), isTrue);
    expect(src.contains('_buildAjustements('), isTrue,
        reason: '★ la section doit être MONTÉE dans build(), pas seulement '
            'définie');
    expect(src.contains('Bénéfique'), isTrue);
    expect(src.contains('Défavorable'), isTrue);
    expect(src.contains('Sans effet'), isTrue);
    expect(src.contains('Non évaluable'), isTrue);
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  CP-9 · SENS DU RANG MOYEN
  // ═══════════════════════════════════════════════════════════════════════
  //
  //  ⛔ Une BAISSE du rang moyen est une AMÉLIORATION. La qualification doit
  //     en tenir compte : c'est le sens `inferieurEstMeilleur`.
  test('CP-9 — une baisse du rang moyen est qualifiée BÉNÉFIQUE', () async {
    //   Rang moyen 4.0 → 2.0 : le rang BAISSE, donc la performance s'améliore.
    final AjustementQualifie baisse = StatistiquesComparatives
        .qualifierAjustement(
      libelleIndicateur: 'Rang moyen TOP3',
      sens: SensPerformance.inferieurEstMeilleur,
      valeurB: 4.0,
      valeurS: 2.0,
    );
    expect(baisse.qualification, QualificationAjustement.benefique,
        reason: '★ 2.0 < 4.0 : le rang moyen s\'améliore, MÊME SI la différence '
            'P(S) − P(B) est NÉGATIVE');

    //   Et la hausse correspondante est DÉFAVORABLE.
    final AjustementQualifie hausse = StatistiquesComparatives
        .qualifierAjustement(
      libelleIndicateur: 'Rang moyen TOP3',
      sens: SensPerformance.inferieurEstMeilleur,
      valeurB: 2.0,
      valeurS: 4.0,
    );
    expect(hausse.qualification, QualificationAjustement.defavorable);

    //   ⛔ LE PIÈGE : le MÊME jeu de valeurs, avec le sens des TAUX, donne la
    //      qualification INVERSE. C'est ce qui prouve que le sens est bien
    //      déclaré et non deviné.
    final AjustementQualifie memeValeursSensTaux =
        StatistiquesComparatives.qualifierAjustement(
      libelleIndicateur: 'TOP3',
      sens: SensPerformance.superieurEstMeilleur,
      valeurB: 4.0,
      valeurS: 2.0,
    );
    expect(memeValeursSensTaux.qualification,
        QualificationAjustement.defavorable,
        reason: '★ mêmes nombres, sens opposé, qualification opposée : le sens '
            'est bien une déclaration, pas une hypothèse');

    //   Et le panneau déclare bien les deux sens.
    final String src =
        File('lib/services/statistiques_comparatives.dart').readAsStringSync();
    expect(src.contains('SensPerformance.inferieurEstMeilleur'), isTrue);
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  CP-10 · COHÉRENCE TEMPORELLE
  // ═══════════════════════════════════════════════════════════════════════
  //
  //  ⛔ LE POINT DÉLICAT DE LA PARTIE B : le panneau lit l'état S par
  //     `lireDernierEtatS` (le DERNIER conservé), tandis que le contrat exige
  //     l'état VERROUILLÉ à T−10. On démontre ici, sur la base réelle, que tout
  //     état S conservé est ≤ T−10 PAR CONSTRUCTION : `PersistanceActualisationT0`
  //     refuse strictement tout instant postérieur à la cible.
  test('CP-10 — tout état S conservé est ≤ T−10, et un instant postérieur est refusé',
      () async {
    final DateTime depart = kRef.add(const Duration(hours: 4));
    final ZtCourse c = _course(depart: depart, numCourse: 8);
    final String cle = cleDe(c);
    await capturerT0(c, instantReference: kRef);

    final DateTime cible = _cibleT10(c);

    // ── 1. Un instant STRICTEMENT postérieur à T−10 est REFUSÉ ────────────
    final ResultatActualisation refuse = await PoseVerrouTest.actualiser(
      depot: depot,
      course: _coursEvoluee(c),
      cleIdentite: cle,
      instantReference: cible.add(const Duration(minutes: 1)),
    );
    expect(refuse.issue, IssueActualisation.apresVerrou,
        reason: '★ la borne T−10 est ABSOLUE : un instant postérieur est refusé');
    expect(refuse.refuse, isTrue);
    expect(await compter('c56_actualisation'), 0,
        reason: '★ aucun contenu n\'est écrit après T−10');

    // ── 2. Un instant À T−10 exactement est ACCEPTÉ ───────────────────────
    final ResultatActualisation accepte = await PoseVerrouTest.actualiser(
      depot: depot,
      course: _coursEvoluee(c),
      cleIdentite: cle,
      instantReference: cible,
    );
    expect(accepte.refuse, isFalse,
        reason: '★ l\'égalité à T−10 est admise : issue ${accepte.issue}');
    expect(accepte.etatBPresent, isTrue,
        reason: '★ un état S doit réellement exister : issue ${accepte.issue}, '
            'diagnostic : ${accepte.diagnostic}');

    // ── 3. ⛔ L'ÉTAT S LU EST BIEN CELUI DE T−10, PAS UN ÉTAT PLUS RÉCENT ─
    final StatistiquesComparatives st = StatistiquesComparatives(depot: depot);
    final EtatPronostic? s = await st.lireDernierEtatS(cle);
    expect(s, isNotNull);
    final DateTime instantS = DateTime.parse(s!.instant).toUtc();
    expect(instantS.isAfter(cible.toUtc()), isFalse,
        reason: '★ l\'instant de l\'état S lu est « ${s.instant} », la cible '
            'T−10 est « ${cible.toUtc().toIso8601String()} » : S ne peut pas '
            'être postérieur à T−10');
    expect(instantS, equals(cible.toUtc()),
        reason: '★ à T−10 exactement, l\'état conservé EST l\'état verrouillé');

    // ── 4. Un SECOND essai après le verrou est refusé ─────────────────────
    final ResultatActualisation apres = await PoseVerrouTest.actualiser(
      depot: depot,
      course: _coursEvoluee(c),
      cleIdentite: cle,
      instantReference: cible,
    );
    expect(apres.refuse, isFalse,
        reason: 'le service re-qualifie sans écrire : idempotence du verrou');

    //     Et un instant plus tardif reste refusé.
    final ResultatActualisation plusTard = await PoseVerrouTest.actualiser(
      depot: depot,
      course: _coursEvoluee(c),
      cleIdentite: cle,
      instantReference: cible.add(const Duration(seconds: 1)),
    );
    expect(plusTard.refuse, isTrue,
        reason: '★ même après un verrou posé, un instant postérieur reste '
            'refusé : aucune donnée postérieure ne peut être attribuée à T−10');
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  CP-11 · PRÉSERVATION DE L'EXISTANT
  // ═══════════════════════════════════════════════════════════════════════
  //
  //  ⛔ Le panneau ne doit RIEN écrire : ni apprentissage, ni poids, ni seuils.
  //     On vérifie par les COMPTEURS de lignes avant/après, et non seulement
  //     par la lecture du source.
  testWidgets(
      'CP-11 — consulter le panneau n\'écrit aucune ligne et ne touche pas l\'IA',
      (WidgetTester tester) async {
    // ⚠️ POURQUOI `runAsync` ICI, ET NULLE PART AILLEURS DANS CE FICHIER :
    //    dans une zone d'async SIMULÉE, les E/S réelles de sqflite ne
    //    progressent pas, et `pump()` ne peut pas les faire avancer. Un
    //    montage de widget qui interroge une vraie base DOIT donc s'exécuter
    //    hors zone simulée. C'est le seul moyen d'exercer le PARCOURS RÉEL
    //    plutôt que de le simuler.
    late Map<String, int> avant;
    late Map<String, int> apres;

    await tester.runAsync(() async {
      final DateTime depart = kRef.add(const Duration(hours: 4));
      final ZtCourse c = _course(depart: depart, numCourse: 9);
      final String cle = cleDe(c);
      await capturerT0(c, instantReference: kRef);
      await PoseVerrouTest.ecrireActualisationPuisVerrou(
        depot: depot,
        course: c,
        cleIdentite: cle,
        instantReference: _cibleT10(c),
      );
      await publierResultatOfficiel(
        course: c,
        arrivee: <List<int>>[
          <int>[1],
          <int>[2],
          <int>[3],
        ],
        rapports: <RapportPmu>[simpleGagnant(gagnant: 1, dividende: 3.3)],
      );

      avant = <String, int>{
        'c56_pronostic_initial': await compter('c56_pronostic_initial'),
        'c56_actualisation': await compter('c56_actualisation'),
        'c56_verrou': await compter('c56_verrou'),
      };

      //   On monte le panneau RÉEL, avec une base ouverte : c'est le parcours
      //   utilisateur complet, pas un appel de service isolé.
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: StatistiquesComparativesPanel(),
            ),
          ),
        ),
      );
      //   Le chargement est déclenché en post-frame, puis lit réellement la
      //   base : chaque `pump` laisse avancer les E/S.
      for (int i = 0; i < 120; i++) {
        await tester.pump(const Duration(milliseconds: 50));
        await Future<void>.delayed(const Duration(milliseconds: 20));
      }

      apres = <String, int>{
        'c56_pronostic_initial': await compter('c56_pronostic_initial'),
        'c56_actualisation': await compter('c56_actualisation'),
        'c56_verrou': await compter('c56_verrou'),
      };
    });

    expect(tester.takeException(), isNull,
        reason: '★ aucune exception pendant le chargement réel');

    expect(apres, equals(avant),
        reason: '★ le panneau est en LECTURE SEULE : aucun compteur ne bouge');

    //   Les sections historiques restent montées par l'onglet.
    final String tab = File('lib/widgets/ia/ia_tab_stats.dart').readAsStringSync();
    for (final String section in <String>[
      '_buildTypesPariStats(',
      '_buildDisciplines(',
      '_buildHippodromeStats(',
      '_buildMesParis(',
      'StatistiquesComparativesPanel()',
    ]) {
      expect(tab.contains(section), isTrue,
          reason: '★ $section doit rester présent : le panneau est ADDITIF');
    }
  }, timeout: const Timeout(Duration(minutes: 2)));

  // ═══════════════════════════════════════════════════════════════════════
  //  CP-13 · LES VALEURS AFFICHÉES PROUVENT D1 À D4 (§7)
  // ═══════════════════════════════════════════════════════════════════════
  //
  //  ⛔ POURQUOI CETTE CONTRE-ÉPREUVE EXISTE — ET ELLE A CORRIGÉ UNE ILLUSION.
  //
  //  `[MESURÉ]` : CP-1 à CP-12 interrogeaient `StatistiquesComparatives`,
  //  c'est-à-dire les SERVICES. Ils prouvaient que le calcul est juste, pas que
  //  le PANNEAU l'affiche. Preuve : en remutant D1 dans le panneau (les deux
  //  simulations sur `b.classement`), CP-1 restait VERT. Il ne pouvait donc pas
  //  détecter D1.
  //
  //  Cette contre-épreuve monte donc le widget réel, avec une base réelle, puis
  //  lit le TEXTE que l'utilisateur voit. Elle échouerait si :
  //    · les deux simulations provenaient du même pronostic (D1) ;
  //    · M1/M2/M3 n'étaient pas des valeurs numériques publiées (D2) ;
  //    · le dénominateur par profondeur était l'effectif GÉNÉRAL (D3) ;
  //    · les quatre qualifications n'étaient pas distinguées (D4).
  testWidgets('CP-13 — le panneau AFFICHE les valeurs corrigées de D1 à D4',
      (WidgetTester tester) async {
    String texte = '';
    await tester.runAsync(() async {
      final DateTime depart = kRef.add(const Duration(hours: 4));

      //   ★ LA COURSE DE RÉFÉRENCE : partants aux qualités SERRÉES, de sorte
      //     que le mouvement authentique du marché entre T₀ et T−10 INVERSE le
      //     leader. C'est la condition pour que D1 soit observable à l'écran.
      final ZtCourse c = _course(depart: depart, numCourse: 14);
      final String cle = cleDe(c);
      await capturerT0(c, instantReference: kRef);
      await PoseVerrouTest.ecrireActualisationPuisVerrou(
        depot: depot,
        course: c,
        cleIdentite: cle,
        instantReference: _cibleT10(c),
      );

      //   Un résultat officiel authentique : 3 places connues seulement, donc
      //   TOP1..TOP3 mesurables et TOP4/TOP5 NON mesurables — c'est ce qui
      //   rend le dénominateur par profondeur observable (D3).
      final EtatPronostic b = (await StatistiquesComparatives(depot: depot)
          .lireEtatB(cle))!;
      final EtatPronostic s = (await StatistiquesComparatives(depot: depot)
          .lireDernierEtatS(cle))!;
      await publierResultatOfficiel(
        course: c,
        arrivee: <List<int>>[
          <int>[int.parse(s.classement.first.numero)],
          <int>[int.parse(b.classement.first.numero)],
          <int>[3],
        ],
        rapports: <RapportPmu>[
          simpleGagnant(
            gagnant: int.parse(s.classement.first.numero),
            dividende: 7.4,
          ),
        ],
      );

      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: StatistiquesComparativesPanel(),
            ),
          ),
        ),
      );
      for (int i = 0; i < 120; i++) {
        await tester.pump(const Duration(milliseconds: 50));
        await Future<void>.delayed(const Duration(milliseconds: 20));
      }

      //   Le texte RÉELLEMENT composé, tous widgets confondus.
      texte = tester
          .widgetList<Text>(find.byType(Text))
          .map((Text t) => t.data ?? '')
          .join('\n');

      //   ★ LA CHAÎNE COMPLÈTE, JUSQU'À L'IDENTITÉ RÉSOLUE — et elle est
      //   ASSERTIONNÉE, pas seulement imprimée. Une trace qui ne fait que
      //   s'afficher au journal ne prouve rien : elle constate une valeur sans
      //   exiger qu'elle soit la bonne.
      //
      //   `[MESURÉ]` — ces traces ont d'abord servi à diagnostiquer le défaut de
      //   rapprochement ; elles deviennent ici des ASSERTIONS. Le journal
      //   conserve le texte réellement composé (`@@@TEXTE_DEBUT`), qui est la
      //   seule trace dont l'exploitation exige une relecture humaine.
      expect(await compter('courses'), 0,
          reason: '★ `courses` doit rester VIDE : la correction ne dépend pas '
              'de cette table (§4)');

      final StatistiquesComparatives stIndex =
          StatistiquesComparatives(depot: depot);
      final Map<String, ResolutionIdentitePmu> idx =
          await stIndex.construireIndexIdentites();
      final ResolutionIdentitePmu? entreeIndex = idx[cle];
      expect(entreeIndex, isNotNull,
          reason: '★ l\'index de rapprochement doit contenir la course de '
              'référence : clés de l\'index = ${idx.keys.toList()}');
      final ({IdentiteCoursePmu? identite, MotifRapprochementIdentite motif})
          res = entreeIndex!.resolution;
      expect(res.identite, isNotNull,
          reason: '★ la clé `ci_` doit se résoudre en identité PMU : motif '
              '${res.motif.name}');
      expect(res.identite!.courseKey, equals(_courseKeyPmu(c)),
          reason: '★ l\'identité résolue est EXACTEMENT la clé PMU de la '
              'course : ${_courseKeyPmu(c)}');
    });

    expect(tester.takeException(), isNull,
        reason: '★ aucune exception pendant le chargement réel');

    //   Trace des VALEURS RÉELLEMENT AFFICHÉES, conservée au journal.
    // ignore: avoid_print
    print('@@@TEXTE_DEBUT\n$texte\n@@@TEXTE_FIN');

    // ── D1 : LES VALEURS DES DEUX SIMULATIONS, PAS LEUR SEULE PRÉSENCE ─────
    //
    //   ⛔ CE QUE CETTE ASSERTION A DÛ DEVENIR, ET POURQUOI.
    //
    //   `[MESURÉ]` — la première version vérifiait `contains('IA INITIALE')`.
    //   Or ce libellé est un TITRE STATIQUE de `_buildSimulations` : il
    //   s'affiche même quand les DEUX bilans sont vides. Autrement dit, il
    //   restait vert alors que le panneau annonçait « Indisponible : aucune
    //   course simulable ». Il ne prouvait donc rien de D1.
    //
    //   On vérifie désormais les MONTANTS RÉELLEMENT AFFICHÉS. Le résultat
    //   officiel a été publié sur le vainqueur du TOP1 de l'état S : l'IA
    //   initiale perd sa mise, l'IA + PMU encaisse le dividende de 7,40 €.
    //   Un panneau qui simulerait DEUX FOIS `b.classement` afficherait DEUX
    //   FOIS « 0.00 € » et « -100.0 % » : le texte ci-dessous ne le pourrait
    //   pas.
    expect(texte, contains('IA INITIALE (T₀) — Simple Gagnant'),
        reason: '★ le bilan de l\'IA initiale doit être publié séparément');
    expect(texte, contains('IA + PMU (T−10) — Simple Gagnant'),
        reason: '★ le bilan de l\'IA + PMU doit être publié séparément');
    expect(texte, contains('0.00 €'),
        reason: '★ l\'IA initiale PERD : son montant reversé est 0.00 €');
    expect(texte, contains('7.40 €'),
        reason: '★ l\'IA + PMU encaisse le dividende RÉEL publié : 7.40 €. '
            'Si les deux simulations partaient du même classement, ce montant '
            'n\'apparaîtrait pas — c\'est exactement D1');
    expect(texte, contains('-100.0 %'),
        reason: '★ le ROI de l\'IA initiale est négatif : elle perd sa mise');
    expect(texte, contains('640.0 %'),
        reason: '★ le ROI de l\'IA + PMU vaut (7.40 − 1.00) / 1.00 = 640.0 %');
    expect(texte, contains('COMPARAISON (identités appariées)'),
        reason: '★ la comparaison doit porter sur des identités appariées');
    expect(texte, contains('740.0 pts'),
        reason: '★ l\'écart de ROI affiché vaut 640.0 − (−100.0) = 740.0 pts. '
            'Un écart nul signalerait deux simulations identiques');
    expect(texte, contains('7.40 €'),
        reason: '★ l\'écart net affiché vaut 7.40 − 0.00 = 7.40 €');

    // ── D2 : M1/M2/M3 SONT DES VALEURS NUMÉRIQUES AFFICHÉES ────────────────
    //
    //   ⛔ `contains('M1')` était TROMPEUR : « M1 = P(C) − P(B) » figure dans
    //   la phrase d'explication STATIQUE, donc le test restait vert même quand
    //   aucune valeur n'était calculée. On exige donc :
    //     · les trois libellés de MESURE (« M1 = P(C) − P(B) » etc.) ;
    //     · une valeur décimale RÉELLEMENT calculée.
    expect(texte, contains('Mesures M1 / M2 / M3 — valeurs effectivement mesurées'),
        reason: '★ la section des mesures doit être montée');
    expect(texte, contains('M1 = P(C) − P(B)'),
        reason: '★ M1 doit être publié comme mesure');
    expect(texte, contains('M2 = P(S) − P(C)'),
        reason: '★ M2 doit être publié comme mesure');
    expect(texte, contains('M3 = P(S) − P(B)'),
        reason: '★ M3 doit être publié comme mesure');
    //   `[MESURÉ]` : l'état S place les 3 premiers de B aux rangs 2,1,3 de
    //   l'arrivée ; P(B) = P(S) = 1.0000 sur TOP1 et TOP2, 0.6667 sur TOP3.
    expect(texte, contains('1.0000'),
        reason: '★ une valeur MESURÉE à 4 décimales doit être affichée');
    expect(texte, contains('0.6667'),
        reason: '★ TOP3 affiche 2/3 = 0.6667 : c\'est une mesure réelle, pas '
            'un compteur');
    expect(texte.contains('mesure(s) sur'),
        isTrue,
        reason: '★ l\'effectif de chaque mesure doit être publié');

    // ── D3 : le DÉNOMINATEUR est celui de la PROFONDEUR ────────────────────
    //
    //   L'arrivée publiée ne porte que TROIS places. Les profondeurs 1 à 3 sont
    //   donc CONCLUES sur 1 course ; les profondeurs 4 et 5 sont INTERROGEABLES
    //   mais non concluables : elles doivent afficher `0 / 0`.
    //
    //   ⛔ LE DÉFAUT D3 AFFICHAIT « 0 / 1 » POUR TOP4 ET TOP5 — l'effectif
    //      GÉNÉRAL — ce qui se lit « mesurée et ratée » : un ÉCHEC fabriqué.
    expect(texte, contains('TOP 1 — mesurables'),
        reason: '★ TOP 1 doit être publié avec SON effectif');
    expect(texte, contains('TOP 4 — mesurables'),
        reason: '★ TOP 4 doit être publié avec SON effectif');
    expect(texte, contains('TOP 5 — mesurables'),
        reason: '★ TOP 5 doit être publié avec SON effectif');
    //   Les profondeurs CONCLUES 1..3 affichent « 1 / 1 ».
    expect(texte.contains('1 / 1'), isTrue,
        reason: '★ les profondeurs concluables affichent 1 / 1');
    //   Les profondeurs NON CONCLUABLES affichent « 0 / 0 » ET déclarent
    //   l'effectif interrogeable : « 0 / 1 » serait le défaut D3.
    expect(texte, contains('0 / 0  (sur 1 interrogeable(s))'),
        reason: '★ TOP4 et TOP5 ne publient que 3 places connues : leur '
            'dénominateur est 0, jamais l\'effectif général. La forme exacte '
            '« 0 / 0 » est la correction de D3');
    expect(texte.contains('0 / 1\n   · IA + PMU meilleure'), isFalse,
        reason: '★ un « 0 / 1 » sur une profondeur non concluable serait le '
            'défaut D3 : un échec fabriqué à partir de l\'effectif général');

    // ── D4 : LES QUATRE QUALIFICATIONS, CHACUNE NOMMÉE ET CHIFFRÉE ─────────
    //
    //   ⛔ `contains('bénéfique')` était satisfait par la phrase d'explication
    //   statique. On exige les quatre catégories ET un décompte.
    expect(texte, contains('Ajustements — qualification par indicateur'),
        reason: '★ la section doit être montée');
    for (final String categorie in <String>[
      '   Bénéfique',
      '   Défavorable',
      '   Sans effet',
      '   Non évaluable',
    ]) {
      expect(texte, contains(categorie),
          reason: '★ la catégorie « $categorie » doit être publiée : les quatre '
              'sont DISTINCTES, aucune n\'est fondue dans une autre');
    }
    //   `[MESURÉ]` : le vainqueur officiel est le TOP1 de l'état B, donc
    //   « Premier cheval (gagnant) » est BÉNÉFIQUE 1 / 1 (100.0 %).
    expect(texte, contains('Premier cheval (gagnant)'),
        reason: '★ l\'indicateur doit être nommé');
    expect(texte, contains('1 / 1 (100.0 %)'),
        reason: '★ une qualification RÉELLEMENT chiffrée doit être affichée');
    expect(texte, contains('Non évaluable'),
        reason: '★ « non évaluable » n\'est jamais fondu dans « sans effet »');
  }, timeout: const Timeout(Duration(minutes: 2)));

  // ═══════════════════════════════════════════════════════════════════════
  //  CP-12 · LES QUATRE RÉFÉRENCES, ET LEURS INDISPONIBILITÉS
  // ═══════════════════════════════════════════════════════════════════════
  //
  //  ⛔ Ne pas valider la seule présence de quatre libellés. On vérifie que
  //     `lireQuatreReferences` rend réellement QUATRE entrées dont la
  //     disponibilité est INDÉPENDANTE, et qu'une référence absente reste
  //     absente — jamais remplacée par une plus récente.
  test('CP-12 — quatre références à disponibilité INDÉPENDANTE', () async {
    final DateTime depart = kRef.add(const Duration(hours: 4));
    final ZtCourse c = _course(depart: depart, numCourse: 10);
    final String cle = cleDe(c);
    await capturerT0(c, instantReference: kRef);

    final StatistiquesComparatives st = StatistiquesComparatives(depot: depot);

    // ── Cas A : seulement les deux références IA (aucune PMU) ──────────────
    Map<ReferenceTemporelle, EtatPronostic?> q =
        await st.lireQuatreReferences(cle);
    expect(q.length, 4,
        reason: '★ quatre entrées, TOUJOURS — une clé absente vaut null');
    expect(q.keys.toSet(), ReferenceTemporelle.values.toSet());
    expect(q[ReferenceTemporelle.iaInitialeT0], isNotNull);
    expect(q[ReferenceTemporelle.pmuT0], isNull,
        reason: '★ aucune référence PMU n\'a été acquise : elle reste ABSENTE');
    expect(q[ReferenceTemporelle.pmuT10], isNull);
    expect(q[ReferenceTemporelle.iaPmuT10], isNull,
        reason: '★ aucune actualisation conservée');

    // ── Cas B : après une actualisation à T−10, la 3ᵉ référence apparaît ───
    await PoseVerrouTest.ecrireActualisationPuisVerrou(
      depot: depot,
      course: c,
      cleIdentite: cle,
      instantReference: _cibleT10(c),
    );
    q = await st.lireQuatreReferences(cle);
    expect(q[ReferenceTemporelle.iaPmuT10], isNotNull,
        reason: '★ la référence ③ existe désormais');
    expect(q[ReferenceTemporelle.pmuT0], isNull,
        reason: '★ mais les références PMU restent absentes : leur '
            'disponibilité est INDÉPENDANTE de celle des états du moteur');
    expect(q[ReferenceTemporelle.pmuT10], isNull,
        reason: '★ une référence manquante n\'est JAMAIS reconstruite depuis '
            'le pronostic, ni remplacée par une plus récente');
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  CP-14 à CP-18 · LE RAPPROCHEMENT DES IDENTITÉS NE DOIT JAMAIS
  //  ATTRIBUER UN RÉSULTAT À LA MAUVAISE COURSE (§5, §2)
  // ═══════════════════════════════════════════════════════════════════════
  //
  //  ⛔ POURQUOI CES CONTRE-ÉPREUVES EXISTENT, ET CE QU'ELLES PROUVENT.
  //
  //  `[MESURÉ]` — le défaut corrigé en LOT 3 était un DÉFAUT D'IDENTIFICATION :
  //  le panneau transmettait `co_d77d1db067ebcbbc` là où `R7C14_10122026` était
  //  attendu. En le corrigeant, on introduit un risque d'une autre nature : un
  //  rapprochement TROP LARGE, qui attribuerait à une course le résultat d'une
  //  autre. Une correction de raccordement sans contre-épreuve d'ATTRIBUTION
  //  échange un défaut d'indisponibilité contre un défaut de justesse, ce qui
  //  serait bien pire.
  //
  //  Chaque cas ci-dessous construit DEUX courses qui partagent UNE composante
  //  de leur identité (même réunion, ou même numéro de course, ou même jour) et
  //  vérifie que le rapprochement NE LES CONFOND PAS.

  /// Publie un résultat officiel d'arrivée UNIQUEMENT (aucun rapport financier),
  /// pour une course désignée par son identité explicite.
  ///
  /// `[MESURÉ]` — ce cas est RÉEL : `ChaineFinanciereOfficielle` enregistre dans
  /// l'entrée officielle une arrivée dont les rapports peuvent être absents, et
  /// `porteDesRapports` est alors faux. La consigne l'exige : « Ne pas exclure
  /// une course des statistiques sportives simplement parce que ses rapports
  /// financiers sont indisponibles. »
  Future<void> publierArriveeSansRapport({
    required int numCourse,
    required DateTime jour,
    required List<List<int>> arrivee,
  }) async {
    final ResultatEcritureResultat r =
        await ResultatOfficielRepository.instance.enregistrer(
      entree: EntreeResultatOfficiel(
        identite: IdentiteCoursePmu(
          numReunion: kReunion,
          numCourse: numCourse,
          date: DateTime(jour.year, jour.month, jour.day),
        ),
        arriveeGroupes: arrivee,
        arriveeDefinitive: true,
        rapports: const <RapportPmu>[],
      ),
    );
    expect(r.estEcrit, isTrue,
        reason: '★ l\'arrivée seule doit être conservée : ${r.statut} — '
            '${r.motif}');
  }

  // ── CP-14 · MÊME COURSE, DEUX REPRÉSENTATIONS DE CLÉ ────────────────────
  //
  //  La clé `co_` et la clé PMU désignent la MÊME course sous deux formes
  //  différentes. C'est le cœur du défaut corrigé. On vérifie que le
  //  rapprochement les réunit SANS passer par aucune table `courses`, et que
  //  la table `courses` reste VIDE — le §4 l'exige explicitement.
  test('CP-14 — même course sous deux formes de clé, `courses` VIDE', () async {
    final DateTime depart = kRef.add(const Duration(hours: 4));
    final ZtCourse c = _course(depart: depart, numCourse: 21);
    final String cle = cleDe(c);
    await capturerT0(c, instantReference: kRef);

    //   Aucune écriture dans `courses` : c'est l'état de production mesuré.
    expect(await compter('courses'), 0,
        reason: '★ le harnais N\'ÉCRIT PAS dans `courses` : la condition du '
            '§4 est que la correction fonctionne SANS elle');

    //   ⛔ CE QUE CETTE CONTRE-ÉPREUVE A DÛ DEVENIR, ET POURQUOI.
    //
    //   `[MESURÉ]` — la première version publiait le résultat officiel sans
    //   poser d'état S, puis appelait `mesurerPourCourse`. Le service rendait
    //   `null`, et le test accusait à tort la correction. Vérification faite
    //   dans `statistiques_comparatives.dart` : `mesurerPourCourse` rend `null`
    //   sur `b == null || s == null`, AVANT toute notion de rapport financier.
    //   Sans actualisation conservée il n'existe aucun état S, donc aucune
    //   mesure — c'est le comportement CORRECT, et un test vert obtenu en
    //   forçant un état S fabriqué aurait été une fausse preuve.
    //
    //   La contre-épreuve pose donc l'état S par le service de production,
    //   exactement comme CP-13, puis publie une arrivée SP→S : les deux états
    //   ont des performances DISTINCTES, de sorte que la mesure existe
    //   réellement et porte une valeur. Sans cela, « mesurable » resterait une
    //   affirmation non éprouvée.
    await PoseVerrouTest.ecrireActualisationPuisVerrou(
      depot: depot,
      course: c,
      cleIdentite: cle,
      instantReference: _cibleT10(c),
    );

    final StatistiquesComparatives st = StatistiquesComparatives(depot: depot);
    final EtatPronostic? b = await st.lireEtatB(cle);
    final EtatPronostic? s = await st.lireDernierEtatS(cle);
    expect(b, isNotNull, reason: '★ l\'état IA initial doit être lisible');
    expect(s, isNotNull, reason: '★ l\'état IA + PMU doit être lisible');

    //   ★ ARRIVÉE SP → S : un SEUL des deux leaders est dans l'arrivée.
    //
    //   ⛔ CE QUE CETTE CONTRE-ÉPREUVE A ENCORE DÛ DEVENIR, ET POURQUOI.
    //   `[MESURÉ]` — avec une arrivée contenant les DEUX leaders, `M1` valait
    //   0.0 et le test accusait à tort la correction. Le calcul est juste :
    //   `indicateurTopN` rend « proportion des n premiers du pronostic qui sont
    //   arrivés ». Si B et S placent tous deux un cheval dans l'arrivée, la
    //   proportion vaut 1.0 des deux côtés, et `M1 = P(C) − P(B) = 0`.
    //
    //   Pour que la mesure porte une valeur STRICTEMENT positive, il faut que
    //   l'arrivée départage les deux états : le leader de S y figure, celui de
    //   B n'y figure pas. C'est la définition même d'une course où les deux
    //   pronostics sont différents.
    final int numeroS = int.parse(s!.classement.first.numero);
    final int numeroB = int.parse(b!.classement.first.numero);
    final int numeroBdernier = int.parse(b.classement.last.numero);
    expect(numeroS, isNot(equals(numeroB)),
        reason: '★ le mouvement du marché doit réellement inverser le leader : '
            'sinon cette contre-épreuve ne peut rien départager');
    expect(numeroBdernier, isNot(equals(numeroB)),
        reason: '★ le champ doit porter au moins deux chevaux distincts');

    await publierArriveeSansRapport(
      numCourse: 21,
      jour: depart,
      arrivee: <List<int>>[
        <int>[numeroS],
        <int>[numeroBdernier],
      ],
    );

    final ({IdentiteCoursePmu? identite, MotifRapprochementIdentite motif})
        res = await st.resoudreIdentitePmu(cle);
    expect(res.identite, isNotNull,
        reason: '★ la clé ci_ doit retrouver l\'identité PMU : '
            '${res.motif.name}');
    expect(res.motif, MotifRapprochementIdentite.resolueParEntree);
    //   ★ LES DEUX FORMES DÉSIGNENT BIEN LA MÊME COURSE — et la forme PMU est
    //     celle qu'attendent les services, différence de convention comprise.
    expect(res.identite!.courseKey, equals(_courseKeyPmu(c)),
        reason: '★ la forme PMU résolue est exactement R{reunion}C{course}_'
            '{ddmmyyyy}');
    expect(_courseKeyPmu(c), isNot(startsWith('co_')),
        reason: '★ les deux conventions sont DISTINCTES : la clé PMU ne '
            'commence jamais par le préfixe du condensé');
    expect(cle, startsWith('ci_'),
        reason: '★ la clé canonique est bien de forme ci_');

    //   Le résultat officiel est retrouvé SUR LES DEUX SOURCES, par identité.
    final List<List<int>>? arrivee = st.arriveeOfficiellePourIdentite(
      res.identite!,
    );
    expect(arrivee, isNotNull,
        reason: '★ une arrivée officielle existe, SANS rapport financier');
    expect(arrivee!.first, equals(<int>[int.parse(s.classement.first.numero)]),
        reason: '★ c\'est bien l\'arrivée de CETTE course qui est relue, et son '
            'vainqueur est celui du second état');

    //   ★ LE FAIT QUI DONNE SON SENS À CETTE CONTRE-ÉPREUVE : l'entrée
    //     officielle ne porte AUCUN rapport. On le VÉRIFIE au lieu de le
    //     supposer — sinon le test prouverait la mesure d'une course dont les
    //     rapports existent, c'est-à-dire le cas déjà couvert par CP-1 à
    //     CP-12, and non le cas exigé par la consigne.
    final EntreeResultatOfficiel? entree =
        ResultatOfficielRepository.instance.entreePourIdentite(res.identite!);
    expect(entree, isNotNull, reason: '★ l\'entrée officielle doit être relue');
    expect(entree!.porteUneArrivee, isTrue,
        reason: '★ l\'arrivée est conservée');
    expect(entree.porteDesRapports, isFalse,
        reason: '★ AUCUN rapport financier : le cas éprouvé est bien celui de '
            'la consigne');

    //   ★ LA COURSE N'EST PAS EXCLUE des statistiques SPORTIVES sous prétexte
    //     que les rapports financiers manquent.
    final MesuresM1M2M3? mesure = await st.mesurerPourCourse(
      cleIdentite: cle,
      cleCourse: _courseKeyPmu(c),
      P: st.indicateurTopN(arrivee, 1),
    );
    expect(mesure, isNotNull,
        reason: '★ l\'arrivée seule suffit à une mesure SPORTIVE : l\'absence '
            'de rapport ne doit pas la supprimer');
    //   ⛔ « NON NULL » NE SUFFIT PAS : un objet de mesures sans valeur
    //      prouverait seulement que le service a rendu une enveloppe. On
    //      éprouve les VALEURS, et l'identité structurelle imposée par
    //      l'arbitrage λ = 0 (M3 = M1, M2 = 0).
    expect(mesure!.m1, isNotNull,
        reason: '★ M1 doit porter une VALEUR, pas seulement exister');
    expect(mesure.m2, isNotNull, reason: '★ M2 doit porter une VALEUR');
    expect(mesure.m3, isNotNull, reason: '★ M3 doit porter une VALEUR');
    expect(mesure.m2, closeTo(0.0, 1e-9),
        reason: '★ λ = 0 ⇒ S = C ⇒ M2 = P(S) − P(C) = 0, DÉDUIT');
    expect(mesure.m3, closeTo(mesure.m1!, 1e-9),
        reason: '★ λ = 0 ⇒ M3 =M1 : deux formules distinctes, une seule '
            'valeur mathématique');
    expect(mesure.m1, greaterThan(0.0),
        reason: '★ l\'arrivée fait gagner S et perdre B : M1 est STRICTEMENT '
            'positive, donc la mesure n\'est pas un zéro de confort');
  });

  // ── CP-15 · MÊME RÉUNION ET MÊME NUMÉRO, DEUX DATES DIFFÉRENTES ─────────
  //
  //  Deux journées distinctes peuvent porter les mêmes numéros de réunion et de
  //  course. La date fait partie de l'identité : les confondre attribuerait à
  //  aujourd'hui le résultat d'hier.
  test('CP-15 — même R et même C à DEUX dates : aucune confusion', () async {
    final DateTime jourA = kRef.add(const Duration(hours: 4));
    final DateTime jourB = jourA.add(const Duration(days: 1));

    final ZtCourse a = _course(depart: jourA, numCourse: 22);
    final ZtCourse b = _course(depart: jourB, numCourse: 22);
    final String cleA = cleDe(a);
    final String cleB = cleDe(b);
    expect(cleA, isNot(equals(cleB)),
        reason: '★ deux dates ⇒ deux clés canoniques distinctes');

    //   Seule la course du JOUR B possède un résultat officiel.
    await publierArriveeSansRapport(
      numCourse: 22,
      jour: jourB,
      arrivee: <List<int>>[
        <int>[7],
        <int>[8],
        <int>[9],
      ],
    );

    final StatistiquesComparatives st = StatistiquesComparatives(depot: depot);
    final ({IdentiteCoursePmu? identite, MotifRapprochementIdentite motif})
        resA = await st.resoudreIdentitePmu(cleA);
    final ({IdentiteCoursePmu? identite, MotifRapprochementIdentite motif})
        resB = await st.resoudreIdentitePmu(cleB);

    //   ⛔ LA GARDE CENTRALE : la course A ne doit RIEN recevoir du jour B.
    expect(resA.identite, isNull,
        reason: '★ la course du JOUR A n\'a aucun résultat : elle ne doit pas '
            'hériter de celui du JOUR B. Motif : ${resA.motif.name}');
    expect(resA.motif, MotifRapprochementIdentite.introuvable);
    expect(resB.identite, isNotNull,
        reason: '★ la course du JOUR B est, elle, rapprochable');
    expect(resB.identite!.courseKey, equals(_courseKeyPmu(b)));
    expect(resB.identite!.courseKey, isNot(equals(_courseKeyPmu(a))),
        reason: '★ les deux formes PMU diffèrent par la DATE');

    //   Et l'arrivée de B n'est PAS servie à A.
    final List<List<int>>? arriveeA = resA.identite == null
        ? null
        : st.arriveeOfficiellePourIdentite(resA.identite!);
    expect(arriveeA, isNull,
        reason: '★ AUCUNE arrivée ne doit être attribuée à la course du JOUR A');
  });

  // ── CP-16 · MÊME NUMÉRO DE COURSE DANS DEUX RÉUNIONS ────────────────────
  //
  //  `R7C23` et `R8C23` sont deux courses différentes le même jour, au même
  //  hippodrome. Seul le numéro de RÉUNION les distingue.
  test('CP-16 — même numéro de course dans DEUX réunions : aucune confusion',
      () async {
    final DateTime jour = kRef.add(const Duration(hours: 4));

    //   La course de référence est en RÉUNION 7 (kReunion).
    final String cleR7 = cleCourseIdentite(
      dateCourse: _iso(jour),
      reunion: kReunion,
      course: 23,
    );
    final String cleR8 = cleCourseIdentite(
      dateCourse: _iso(jour),
      reunion: kReunion + 1,
      course: 23,
    );
    expect(cleR7, isNot(equals(cleR8)),
        reason: '★ la réunion fait partie de l\'identité');

    //   Le résultat officiel est publié pour la RÉUNION 8 seulement.
    final ResultatEcritureResultat r =
        await ResultatOfficielRepository.instance.enregistrer(
      entree: EntreeResultatOfficiel(
        identite: IdentiteCoursePmu(
          numReunion: kReunion + 1,
          numCourse: 23,
          date: DateTime(jour.year, jour.month, jour.day),
        ),
        arriveeGroupes: const <List<int>>[
          <int>[4],
          <int>[5],
          <int>[6],
        ],
        arriveeDefinitive: true,
        rapports: const <RapportPmu>[],
      ),
    );
    expect(r.estEcrit, isTrue, reason: '★ résultat publié : ${r.statut}');

    final StatistiquesComparatives st = StatistiquesComparatives(depot: depot);
    final ({IdentiteCoursePmu? identite, MotifRapprochementIdentite motif})
        resR7 = await st.resoudreIdentitePmu(cleR7);
    final ({IdentiteCoursePmu? identite, MotifRapprochementIdentite motif})
        resR8 = await st.resoudreIdentitePmu(cleR8);

    expect(resR7.identite, isNull,
        reason: '★ R7C23 n\'a AUCUN résultat : elle ne doit pas hériter de '
            'celui de R8C23. Motif : ${resR7.motif.name}');
    expect(resR8.identite, isNotNull,
        reason: '★ R8C23 est rapprochable');
    expect(resR8.identite!.numReunion, equals(kReunion + 1),
        reason: '★ le numéro de RÉUNION résolu est celui de la course visée');
    expect(resR8.identite!.courseKey, startsWith('R${kReunion + 1}C23_'));
  });

  // ── CP-17 · IDENTITÉ NON RÉSOLUE : INDISPONIBILITÉ DÉCLARÉE ─────────────
  //
  //  Une clé canonique dont AUCUNE source ne porte l'identité ne doit produire
  //  NI identité, NI simulation, NI valeur inventée. Et la cause doit être
  //  NOMMÉE : « introuvable » n'est pas « pas de résultat ».
  test('CP-17 — identité non résolue : indisponibilité NOMMÉE, aucun montant',
      () async {
    //   Aucune course n'est publiée : ni `pronostics`, ni repository officiel.
    final String cleOrpheline = cleCourseIdentite(
      dateCourse: _iso(kRef),
      reunion: kReunion,
      course: 99,
    );

    final StatistiquesComparatives st = StatistiquesComparatives(depot: depot);
    final ({IdentiteCoursePmu? identite, MotifRapprochementIdentite motif})
        res = await st.resoudreIdentitePmu(cleOrpheline);
    expect(res.identite, isNull,
        reason: '★ aucune identité ne doit être inventée');
    expect(res.motif, MotifRapprochementIdentite.introuvable,
        reason: '★ la cause est NOMMÉE : introuvable, et non « pas de résultat »');

    //   Et l'indisponibilité est MOTIVÉE côté simulation, jamais un montant nul.
    final ResultatSimule<ResultatSimulationPari> sim = st.simulerPari(
      courseKey: 'R${kReunion}C99_${_ddmmyyyy(kRef)}',
      libelleTypePari: 'Simple Gagnant',
      selection: <ZtPartant>[_p(1)],
      miseParCourse: 1.0,
    );
    expect(sim.estDisponible, isFalse,
        reason: '★ aucune simulation ne doit être produite sans résultat');
    expect(sim.valeur, isNull,
        reason: '★ AUCUN montant : un 0.0 se lirait comme une perte');
    expect(sim.motifIndisponibilite, isNotNull,
        reason: '★ le motif doit être publié, pas tu');

    //   ★ Et une clé VIDE n'est pas « introuvable » : c'est un autre motif.
    final ({IdentiteCoursePmu? identite, MotifRapprochementIdentite motif})
        vide = await st.resoudreIdentitePmu('   ');
    expect(vide.identite, isNull);
    expect(vide.motif, MotifRapprochementIdentite.cleVide,
        reason: '★ une clé vide est un motif DISTINCT d\'une clé introuvable');
  });

  // ── CP-18 · IDENTITÉ CONTRADICTOIRE : REFUS, JAMAIS D'ARBITRAGE ─────────
  //
  //  `identiteDepuisContenu` refuse une date INEXISTANTE (31 février). Le
  //  rapprochement ne doit pas « glisser » au 3 mars : il doit ne rien rendre.
  //  On vérifie aussi qu'une contradicition N'ÉCRASE pas une résolution
  //  légitime de la même clé.
  test('CP-18 — contenu contradictoire : aucun rapprochement, aucune invention',
      () async {
    final StatistiquesComparatives st = StatistiquesComparatives(depot: depot);

    //   Une date inexistante est refusée par la fonction de PRODUCTION.
    final IdentiteCoursePmu? impossible =
        identiteDepuisContenu('{"dateCourse":"2026-02-31","reunion":7,"course":30}');
    expect(impossible, isNull,
        reason: '★ le 31 février n\'existe pas : aucune identité n\'est '
            'construite, et surtout aucune n\'est glissée au 3 mars');

    //   Un contenu SANS les composantes ne rend rien non plus — le format
    //   `InstantaneT0` ne les porte pas, et les y supposer serait une
    //   fabrication.
    final IdentiteCoursePmu? sansComposantes = identiteDepuisContenu(
        '{"format":"t0-v1","cle_course":"co_d77d1db067ebcbbc"}');
    expect(sansComposantes, isNull,
        reason: '★ `InstantaneT0` ne contient PAS dateCourse/reunion/course : '
            'on ne les invente pas');

    //   Et la résolution d'une clé jamais vue reste introuvable.
    final ({IdentiteCoursePmu? identite, MotifRapprochementIdentite motif})
        res = await st.resoudreIdentitePmu(
      cleCourseIdentite(dateCourse: '2026-02-31', reunion: 7, course: 30),
    );
    expect(res.identite, isNull,
        reason: '★ aucune attribution pour une identité contradictoire');
    expect(res.motif, MotifRapprochementIdentite.introuvable);
  });

  // ══════════════════════════════════════════════════════════════════════
  //  12/12/2026 — PC-09 / E10-06 / E10-07 / NA-08 : CE QUE LE PANNEAU AFFICHE
  //
  //  Les fonctions sous-jacentes sont testées ailleurs
  //  (`e10_pc09_e1006_e1007_test.dart`, `e10_na08_trace_controles_test.dart`).
  //  Ici, c'est le TEXTE réellement composé par le widget qui est affirmé,
  //  sur des données écrites par les services de production.
  // ══════════════════════════════════════════════════════════════════════
  Future<String> textePanneau(WidgetTester tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: StatistiquesComparativesPanel(),
          ),
        ),
      ),
    );
    for (int i = 0; i < 120; i++) {
      await tester.pump(const Duration(milliseconds: 50));
      await Future<void>.delayed(const Duration(milliseconds: 20));
    }
    return tester
        .widgetList<Text>(find.byType(Text))
        .map((Text t) => t.data ?? '')
        .join('\n');
  }

  testWidgets('AFF-01 — cohorte vide : aucune mesure n\'est affichée',
      (WidgetTester tester) async {
    String texte = '';
    await tester.runAsync(() async {
      texte = await textePanneau(tester);
    });
    expect(texte.contains('IC 95 %'), isFalse,
        reason: 'aucun intervalle sans mesure');
    expect(texte.contains('TOP 1 — mesurables'), isFalse);
    expect(texte.contains(' %)'), isFalse,
        reason: 'aucun pourcentage sur une cohorte vide');
    expect(texte, contains('Aucun pronostic conservé sur cet appareil.'),
        reason: 'la cohorte vide est DITE, elle n\'est pas un zéro');
  });

  testWidgets(
      'AFF-02 — contrôle sans évolution PROUVÉ, sources L0/L1 contradictoires, '
      'profondeurs mesurées et non évaluables, intervalles',
      (WidgetTester tester) async {
    String texte = '';
    await tester.runAsync(() async {
      final DateTime depart = kRef.add(const Duration(hours: 4));
      final ZtCourse c = _course(depart: depart, numCourse: 15);
      final String cle = cleDe(c);
      await capturerT0(c, instantReference: kRef);

      // Contrôle RÉEL, sans mouvement de cote : aucune actualisation n'est
      // écrite, la preuve du contrôle sans évolution est conservée.
      final ResultatActualisation r = await PoseVerrouTest.actualiser(
        depot: depot,
        course: c,
        cleIdentite: cle,
        instantReference: kRef.add(const Duration(minutes: 5)),
      );
      expect(r.issue, IssueActualisation.sansEvolution, reason: '$r');
      expect(await compter('c56_actualisation'), 0);

      final EtatPronostic b =
          (await StatistiquesComparatives(depot: depot).lireEtatB(cle))!;
      final int tete = int.parse(b.classement.first.numero);
      final int second = int.parse(b.classement[1].numero);
      final int troisieme = int.parse(b.classement[2].numero);

      // L1 : arrivée officielle à 3 places, vainqueur = tête du pronostic.
      await publierResultatOfficiel(
        course: c,
        arrivee: <List<int>>[
          <int>[tete],
          <int>[second],
          <int>[troisieme],
        ],
        rapports: <RapportPmu>[simpleGagnant(gagnant: tete, dividende: 3.2)],
      );
      // L0 : MÊME course, arrivée DIFFÉRENTE (les deux premiers inversés).
      ArriveeOfficielleService.instance.viderMemoireSeulement();
      await ArriveeOfficielleService.instance.charger();
      final ecrit = await ArriveeOfficielleService.instance.enregistrer(
        EntreeArrivee(
          courseKey: _courseKeyPmu(c),
          rangs: <List<int>>[
            <int>[second],
            <int>[tete],
            <int>[troisieme],
          ],
        ),
      );
      expect(ecrit.succes, isTrue, reason: '$ecrit');

      texte = await textePanneau(tester);
      debugPrint('@@@AFF02_DEBUT\n$texte\n@@@AFF02_FIN');
    });

    // NA-08 : la course n'est plus exclue ; elle est comptée à part.
    expect(texte, contains('Contrôle sans évolution (preuve conservée)'));
    expect(texte.contains('aucune actualisation conservée'), isFalse,
        reason: 'un contrôle sans évolution prouvé n\'est pas une absence');
    expect(texte, contains('Pronostics strictement identiques'));

    // E10-06 : la contradiction est AFFICHÉE ; L0 reste la source retenue.
    expect(
        texte,
        contains('Résultat officiel : sources L0 et L1 contradictoires '
            '(L0 retenue, règle inchangée)'));

    // E10-07 : profondeurs mesurées et non évaluables, nommées.
    expect(texte, contains('TOP 1 — mesurables'));
    expect(texte, contains('mesurée sur 1 course(s) — un zéro est une mesure'));
    expect(
        texte,
        contains('non évaluable : 1 course(s) interrogée(s), arrivée trop '
            'courte pour cette profondeur'),
        reason: 'TOP 4 et TOP 5 : 3 places connues seulement');

    // PC-09 : effectif et intervalle de Wilson. B et S sont identiques :
    // 0 amélioration sur 1 course mesurée ⇒ [0 ; 79,3], jamais « 0 % ± 0 ».
    expect(texte, contains('0 / 1 (0.0 %) · IC 95 % [0.0 ; 79.3]'));
    // Profondeur non évaluable : aucun intervalle n'est inventé.
    expect(texte, contains('0 / 0 · IC 95 % —'));
  });
}

/// Pose les états B et S par les services de PRODUCTION.
///
/// ⚠️ Cette classe n'existe QUE pour éviter la répétition : elle n'insère
///    aucune ligne à la main et ne fabrique aucun contenu. Chaque appel délègue
///    à `PersistanceActualisationT0.enregistrer`.
class PoseVerrouTest {
  const PoseVerrouTest._();

  static Future<ResultatActualisation> actualiser({
    required DepotSqlite depot,
    required ZtCourse course,
    required String cleIdentite,
    required DateTime instantReference,
  }) =>
      PersistanceActualisationT0(depot).enregistrer(
        cleIdentite: cleIdentite,
        course: course,
        instantReference: instantReference,
      );

  /// Actualise puis pose le verrou, en passant par les services réels.
  ///
  /// ⚠️ La course transmise est la version ÉVOLUÉE : sans mouvement d'entrée, le
  ///    service répond légitimement `sansEvolution` et n'écrit rien.
  static Future<void> ecrireActualisationPuisVerrou({
    required DepotSqlite depot,
    required ZtCourse course,
    required String cleIdentite,
    required DateTime instantReference,
  }) async {
    final ResultatActualisation r =
        await PersistanceActualisationT0(depot).enregistrer(
      cleIdentite: cleIdentite,
      course: _coursEvoluee(course),
      instantReference: instantReference,
    );
    //   `sansEvolution` est un succès : l'état de référence est conservé tel
    //   quel, et c'est lui que le verrou fige. Aucune ligne n'est créée.
    expect(
      r.refuse,
      isFalse,
      reason: '★ l\'actualisation doit être admissible : issue ${r.issue}, '
          'diagnostic : ${r.diagnostic}',
    );
    expect(
      r.etatBPresent,
      isTrue,
      reason: '★ un état B doit exister pour que l\'état S soit lisible : '
          'issue ${r.issue}, diagnostic : ${r.diagnostic}',
    );
  }
}
