// ═══════════════════════════════════════════════════════════════════════════
//  É10 RENFORCÉE · E10-02 — IDENTITÉS VALIDES ET CONTRADICTOIRES
//  « Deux identités valides désignant deux courses différentes ne doivent
//    jamais conduire à attribuer à l'une le résultat officiel de l'autre. »
// ═══════════════════════════════════════════════════════════════════════════
//
//  POURQUOI CE FICHIER EXISTE
//  ──────────────────────────
//  `[MESURÉ, lecture]` CP-18 (`l3_e9_d1_d4_panneau_raccordement_test.dart`)
//  porte trois assertions : une date inexistante refusée, un contenu sans
//  composantes refusé, une clé cherchée dans un index VIDE rendue
//  « introuvable ». Il ne construit AUCUNE identité valide et n'exerce ni
//  `ambigu` ni `contradictoire`. Il éprouve « identité invalide », pas « deux
//  identités valides distinctes ».
//
//  CE QUE LA LECTURE DU CODE ÉTABLIT `[DÉRIVÉ]`
//  ───────────────────────────────────────────
//  `construireIndexIdentites` calcule la clé `ci_` DEPUIS l'identité qu'il
//  range sous cette clé. Deux identités valides distinctes ne partagent donc
//  une clé que par collision du condensé (SHA-256 tronqué à 64 bits). La
//  protection réelle est STRUCTURELLE ; les branches `ambigu` et
//  `contradictoire` de `ResolutionIdentitePmu` ne sont atteintes par aucun
//  chemin de production. IC-3 les exerce directement, IC-2 mesure qu'elles ne
//  se déclenchent pas.
//
//  CE QUE CE FICHIER NE COUVRE PAS
//  ───────────────────────────────
//  Le stockage L1 lu par clé (clé de shard ≠ identité portée par l'entrée) :
//  anomalie DÉMONTRÉE et NON corrigée, contre-épreuves conservées dans
//  `tool/journaux/e10_02_ce_anomalies_test.dart.txt`. Voir le suivi d'É10.

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:pronostic_hippique/data/connaissances/_adapters/depot_sqlite.dart';
import 'package:pronostic_hippique/data/connaissances/_adapters/pont_elo.dart';
import 'package:pronostic_hippique/data/connaissances/_core/depot.dart';
import 'package:pronostic_hippique/data/connaissances/_core/identifiants.dart'
    show cleCourse, cleCourseIdentite;
import 'package:pronostic_hippique/data/connaissances/_services/purge_pronostics_sqlite.dart';
import 'package:pronostic_hippique/models/zt_models.dart';
import 'package:pronostic_hippique/services/arrivee_officielle_service.dart';
import 'package:pronostic_hippique/services/chaine_financiere_officielle.dart';
import 'package:pronostic_hippique/services/gain_calculator.dart'
    show RapportPmu;
import 'package:pronostic_hippique/services/resolution_gain_ticket_pmu.dart'
    show ResultatOfficielCourse;
import 'package:pronostic_hippique/services/resultat_officiel_repository.dart';
import 'package:pronostic_hippique/services/statistiques_comparatives.dart';

String _iso(DateTime d) => '${d.year.toString().padLeft(4, '0')}-'
    '${d.month.toString().padLeft(2, '0')}-'
    '${d.day.toString().padLeft(2, '0')}';

/// La clé canonique, calculée par la fonction de PRODUCTION.
String _ci(IdentiteCoursePmu i) => cleCourseIdentite(
      dateCourse: _iso(i.date),
      reunion: i.numReunion,
      course: i.numCourse,
    );

String _contenu(String r, String c, String dateIso) =>
    '{"version":1,"auteurRevendique":"E10-02","classement":[3,1,7],'
    '"reunion":$r,"course":$c,"dateCourse":"$dateIso"}';

RapportPmu _simpleGagnant(int gagnant, double dividende) => RapportPmu(
      typePari: 'E_SIMPLE_GAGNANT',
      combinaison: '$gagnant',
      dividende: dividende,
      estOrdre: true,
      libelleOfficiel: 'Simple Gagnant',
      codePariOfficiel: 'E_SIMPLE_GAGNANT',
    );

ZtPartant _partant(int n) => ZtPartant(
      numero: '$n',
      nom: 'CHEVAL_$n',
      driver: 'D$n',
      entraineur: 'E$n',
      proprietaire: 'P$n',
      gains: '10000',
      record: '1\'12"0',
      musique: '1a2a3a',
      cote: '5.0',
      ageSexe: '6 M',
    );

/// Une course valide, son arrivée officielle et son vainqueur.
class _Cas {
  const _Cas(this.nom, this.identite, this.arrivee, this.dividende);
  final String nom;
  final IdentiteCoursePmu identite;
  final List<List<int>> arrivee;
  final double dividende;
  int get vainqueur => arrivee.first.first;
  String get texte => arrivee.map((List<int> g) => g.join(',')).join('-');
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory racine;
  late DepotSqlite depot;
  final ResultatOfficielRepository repo = ResultatOfficielRepository.instance;
  final PurgePronosticsSqlite purge = PurgePronosticsSqlite.instance;

  final DateTime j10 = DateTime(2026, 12, 10);
  final DateTime j11 = DateTime(2026, 12, 11);

  IdentiteCoursePmu id(int r, int c, DateTime d) {
    final IdentiteCoursePmu? i =
        IdentiteCoursePmu.construire(date: d, numReunion: r, numCourse: c);
    expect(i, isNotNull, reason: 'R${r}C$c ${_iso(d)} doit être VALIDE');
    return i!;
  }

  //   Les quatre combinaisons de contradiction exigées : deux réunions le même
  //   jour (A/B), deux courses d'une même réunion (A/C), même réunion et même
  //   numéro à deux dates (A/D).
  //
  //   ⚠️ Les quatre arrivées sont des permutations CIRCULAIRES des mêmes
  //      numéros : chaque vainqueur figure dans les quatre arrivées, premier
  //      dans la sienne seulement. `[MESURÉ]` un cheval ABSENT de l'arrivée
  //      rend « non déterminé » (`aucunRapportExact`) et non `perdu` ; le cas
  //      « présent mais non gagnant ⇒ perdu » est celui que CP-1 mesure déjà.
  late final List<_Cas> cas = <_Cas>[
    _Cas('A=R7C14@10', id(7, 14, j10),
        const <List<int>>[<int>[3], <int>[9], <int>[5], <int>[2]], 3.1),
    _Cas('B=R8C14@10', id(8, 14, j10),
        const <List<int>>[<int>[9], <int>[5], <int>[2], <int>[3]], 9.2),
    _Cas('C=R7C15@10', id(7, 15, j10),
        const <List<int>>[<int>[5], <int>[2], <int>[3], <int>[9]], 5.3),
    _Cas('D=R7C14@11', id(7, 14, j11),
        const <List<int>>[<int>[2], <int>[3], <int>[9], <int>[5]], 2.4),
  ];

  setUpAll(sqfliteFfiInit);

  setUp(() async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    //   Singletons : sans remise à zéro, une entrée publiée par un cas
    //   survivrait au suivant et la démonstration serait invalide.
    await repo.viderPourTest();
    await repo.charger();
    ArriveeOfficielleService.instance.viderMemoireSeulement();
    ArriveeOfficielleService.instance.derniereErreur = null;
    await ArriveeOfficielleService.instance.charger();
    await PontElo.instance.fermer();

    racine = Directory.systemTemp.createTempSync('e10_02_ic_');
    PontElo.instance.utiliserFabrique(databaseFactoryFfi);
    expect(await PontElo.instance.ouvrir(racineForcee: racine.path), isTrue,
        reason: '★ base SQLite AUTHENTIQUE obligatoire');
    depot = PontElo.instance.depotPourSauvegarde!;
  });

  tearDown(() async {
    purge.reinitialiserInjectionsPourTest();
    await PontElo.instance.fermer();
    if (racine.existsSync()) racine.deleteSync(recursive: true);
  });

  Future<DepotConnaissances?> fournisseur() async => depot;

  Future<void> publier(_Cas c) async {
    final ResultatEcritureResultat r = await repo.enregistrer(
      entree: EntreeResultatOfficiel(
        identite: c.identite,
        arriveeGroupes: c.arrivee,
        arriveeDefinitive: true,
        rapports: <RapportPmu>[_simpleGagnant(c.vainqueur, c.dividende)],
      ),
    );
    expect(r.estEcrit, isTrue,
        reason: '★ ${c.nom} : résultat officiel non conservé (${r.statut})');
  }

  Future<void> insererPronostic(String empreinte, String contenu,
          String dateIso) =>
      depot.insererPronostic(
          empreinte: empreinte, contenu: contenu, dateCourse: dateIso);

  // ═════════════════════════════════════════════════════════════════════════
  //  IC-1 — TÉMOIN POSITIF : une course, toutes ses représentations
  // ═════════════════════════════════════════════════════════════════════════

  test('IC-1 — témoin positif : les représentations compatibles d\'une même '
      'course se rejoignent, sans fausse ambiguïté', () async {
    final _Cas a = cas.first;
    final String cle = _ci(a.identite);

    //   ① Représentations qui ne passent PAS par l'index.
    expect(identiteDepuisContenu(_contenu('7', '14', '2026-12-10')), a.identite,
        reason: '★ contenu à composantes entières');
    expect(identiteDepuisContenu(_contenu('7.0', '14.0', '2026-12-10')),
        a.identite,
        reason: '★ contenu à composantes doubles EXACTES : même course');
    expect(IdentiteCoursePmu.depuisCourseKey('R7C14_10122026'), a.identite,
        reason: '★ clé PMU R{r}C{c}_{ddmmyyyy} : même course');
    //   Deux graphies d'hippodrome ⇒ deux clés techniques `co_`, UNE clé `ci_`.
    expect(
        cleCourse(
            dateCourse: '2026-12-10',
            reunion: 7,
            course: 14,
            hippodrome: 'VINCENNES'),
        isNot(equals(cleCourse(
            dateCourse: '2026-12-10',
            reunion: 7,
            course: 14,
            hippodrome: 'PARIS-VINCENNES'))),
        reason: '★ `co_` dépend de l\'hippodrome : ce n\'est pas la clé de '
            'rapprochement');
    expect(cle, startsWith('ci_'));

    //   ② Deux lignes `pronostics` de la même course, SANS résultat officiel.
    await insererPronostic('ic1-int', _contenu('7', '14', '2026-12-10'),
        '2026-12-10');
    await insererPronostic('ic1-double', _contenu('7.0', '14.0', '2026-12-10'),
        '2026-12-10');

    final StatistiquesComparatives avant = StatistiquesComparatives(depot: depot);
    final Map<String, ResolutionIdentitePmu> indexAvant =
        await avant.construireIndexIdentites();
    expect(indexAvant.keys.toList(), <String>[cle],
        reason: '★ deux représentations ⇒ UNE seule course candidate');
    expect(indexAvant[cle]!.identites, <IdentiteCoursePmu>{a.identite},
        reason: '★ aucune fausse ambiguïté : le Set fusionne la même course');
    final ({IdentiteCoursePmu? identite, MotifRapprochementIdentite motif})
        resAvant = await avant.resoudreIdentitePmu(cle);
    expect(resAvant.identite, a.identite);
    expect(resAvant.motif, MotifRapprochementIdentite.resolueParContenu,
        reason: '★ résolue par le SEUL contenu : aucun résultat n\'est publié');
    expect(avant.arriveeOfficiellePourIdentite(resAvant.identite!), isNull,
        reason: '★ « identité résolue » n\'est pas « résultat disponible »');

    //   ③ Le résultat officiel arrive : troisième représentation, même course.
    await publier(a);
    final StatistiquesComparatives apres = StatistiquesComparatives(depot: depot);
    final Map<String, ResolutionIdentitePmu> indexApres =
        await apres.construireIndexIdentites();
    expect(indexApres.keys.toList(), <String>[cle]);
    expect(indexApres[cle]!.identites.length, 1,
        reason: '★ trois sources, une identité : toujours aucune ambiguïté');
    expect(indexApres[cle]!.contradictoire, isFalse);
    final ({IdentiteCoursePmu? identite, MotifRapprochementIdentite motif})
        resApres = await apres.resoudreIdentitePmu(cle);
    expect(resApres.identite, a.identite);
    expect(resApres.motif, MotifRapprochementIdentite.resolueParEntree);
    expect(apres.arriveeOfficiellePourIdentite(resApres.identite!), a.arrivee,
        reason: '★ c\'est le résultat de CETTE course qui est relu');
  });

  // ═════════════════════════════════════════════════════════════════════════
  //  IC-2 — QUATRE IDENTITÉS VALIDES, DISTINCTES, TOUTES AVEC RÉSULTAT
  // ═════════════════════════════════════════════════════════════════════════
  //
  //  CP-15 et CP-16 ne publient qu'UN résultat : ils prouvent « pas
  //  d'héritage ». Ici CHAQUE course a le sien : on prouve « pas d'échange ».

  test('IC-2 — deux réunions, deux courses, deux dates : chaque course valide '
      'retrouve SON résultat jusqu\'aux consommateurs', () async {
    // ── a) Validité individuelle et différence effective ──────────────────
    for (final _Cas c in cas) {
      expect(c.identite.estValide, isTrue, reason: '★ ${c.nom} est valide');
    }
    expect(cas.map((_Cas c) => c.identite).toSet().length, 4,
        reason: '★ quatre identités DIFFÉRENTES au sens de `==`');
    expect(cas.map((_Cas c) => c.identite.courseKey).toSet().length, 4);
    expect(cas.map((_Cas c) => _ci(c.identite)).toSet().length, 4,
        reason: '★ quatre clés canoniques distinctes');
    expect(cas.map((_Cas c) => c.texte).toSet().length, 4,
        reason: '★ quatre arrivées distinctes : un échange serait VISIBLE');

    // ── b) Chacune est résoluble ISOLÉMENT, et seule ───────────────────────
    for (final _Cas seul in cas) {
      await repo.viderPourTest();
      await publier(seul);
      final StatistiquesComparatives st = StatistiquesComparatives(depot: depot);
      for (final _Cas c in cas) {
        final ({IdentiteCoursePmu? identite, MotifRapprochementIdentite motif})
            res = await st.resoudreIdentitePmu(_ci(c.identite));
        if (identical(c, seul)) {
          expect(res.identite, seul.identite,
              reason: '★ ${seul.nom} seule : résolue');
        } else {
          expect(res.identite, isNull,
              reason: '★ ${c.nom} ne doit rien hériter de ${seul.nom}');
          expect(res.motif, MotifRapprochementIdentite.introuvable);
        }
      }
    }

    // ── c) Confrontation : les quatre ensemble, dans le même contexte ──────
    await repo.viderPourTest();
    for (final _Cas c in cas) {
      await insererPronostic(
          'ic2-${c.nom}',
          _contenu('${c.identite.numReunion}', '${c.identite.numCourse}',
              _iso(c.identite.date)),
          _iso(c.identite.date));
      await publier(c);
    }

    final StatistiquesComparatives st = StatistiquesComparatives(depot: depot);
    final Map<String, ResolutionIdentitePmu> index =
        await st.construireIndexIdentites();
    expect(index.length, 4, reason: '★ quatre courses candidates, pas moins');
    for (final ResolutionIdentitePmu r in index.values) {
      expect(r.identites.length, 1,
          reason: '★ une clé canonique ne porte qu\'UNE identité : la '
              'protection est structurelle (clé calculée depuis l\'identité)');
      expect(r.contradictoire, isFalse);
    }

    for (final _Cas c in cas) {
      // Index → identité → arrivée officielle.
      final ({IdentiteCoursePmu? identite, MotifRapprochementIdentite motif})
          res = await st.resoudreIdentitePmu(_ci(c.identite));
      expect(res.identite, c.identite, reason: '★ ${c.nom} : SA propre identité');
      expect(res.motif, MotifRapprochementIdentite.resolueParEntree);
      expect(st.arriveeOfficiellePourIdentite(res.identite!), c.arrivee,
          reason: '★ ${c.nom} : SON arrivée, pas celle d\'une voisine');

      // Simulation financière : le vainqueur de `c` joué sur CHAQUE course.
      for (final _Cas cible in cas) {
        final ResultatSimule<ResultatSimulationPari> sim = st.simulerPari(
          courseKey: cible.identite.courseKey,
          libelleTypePari: 'Simple Gagnant',
          selection: <ZtPartant>[_partant(c.vainqueur)],
          miseParCourse: 1.0,
        );
        expect(sim.estDisponible, isTrue,
            reason: '★ ${c.nom}→${cible.nom} : ${sim.motifIndisponibilite}');
        expect(
            sim.valeur!.etat,
            identical(c, cible)
                ? IssueSimulation.attribue
                : IssueSimulation.perdu,
            reason: '★ le n°${c.vainqueur} ne gagne QUE sur ${c.nom} ; joué '
                'sur ${cible.nom}, un gain trahirait un rapport mal associé');
        if (identical(c, cible)) {
          expect(sim.valeur!.montantGagne, closeTo(c.dividende, 1e-9),
              reason: '★ le dividende reversé est celui de ${c.nom} : les '
                  'quatre dividendes sont distincts');
        } else {
          expect(sim.valeur!.montantGagne, 0.0);
        }
      }
    }

    // ── d) Raccordement : chaque pronostic reçoit SON résultat, en base ────
    for (final _Cas c in cas) {
      final RapportRaccordement rap = await raccorderResultatOfficielCourse(
          identite: c.identite, fournisseurDepot: fournisseur);
      expect(rap.statut, StatutRaccordement.rattache, reason: '★ ${c.nom}');
      expect(rap.marquees, 1,
          reason: '★ ${c.nom} : UNE ligne marquée, pas ses voisines');
    }
    final Map<String, String?> ecrits = <String, String?>{};
    for (final String d in <String>[_iso(j10), _iso(j11)]) {
      for (final PronosticConserve l
          in await depot.chargerPronosticsAvecEmpreinte(d)) {
        ecrits[l.empreinte] = l.resultatOfficiel;
      }
    }
    expect(ecrits, <String, String?>{
      for (final _Cas c in cas) 'ic2-${c.nom}': c.texte,
    }, reason: '★ `pronostics.resultat_officiel` : aucun échange entre courses');

    // ── e) SECOND chemin de raccordement : résultat DÉJÀ obtenu ────────────
    //
    //   `raccorderResultatOfficielDejaObtenu` passe par `_raccorderAvecTexte`,
    //   qui porte SON PROPRE rapprochement exact. `[MESURÉ]` aucun test ne
    //   l'éprouvait avec des pronostics de courses voisines : sa mutation
    //   laissait toute la suite verte. Un second jeu de lignes, encore sans
    //   résultat, est raccordé par ce chemin.
    for (final _Cas c in cas) {
      await insererPronostic(
          'ic2b-${c.nom}',
          _contenu('${c.identite.numReunion}', '${c.identite.numCourse}',
                  _iso(c.identite.date))
              .replaceFirst('"E10-02"', '"E10-02-B"'),
          _iso(c.identite.date));
    }
    for (final _Cas c in cas) {
      final RapportRaccordement rap = await raccorderResultatOfficielDejaObtenu(
        identite: c.identite,
        resultat: ResultatOfficielCourse(
          arriveeGroupes: c.arrivee,
          arriveeDefinitive: true,
          rapports: <RapportPmu>[_simpleGagnant(c.vainqueur, c.dividende)],
        ),
        fournisseurDepot: fournisseur,
      );
      expect(rap.statut, StatutRaccordement.rattache, reason: '★ ${c.nom}');
      expect(rap.marquees, 1,
          reason: '★ ${c.nom} (résultat déjà obtenu) : UNE ligne nouvelle '
              'marquée, pas les lignes des courses voisines');
    }
    final Map<String, String?> ecritsB = <String, String?>{};
    for (final String d in <String>[_iso(j10), _iso(j11)]) {
      for (final PronosticConserve l
          in await depot.chargerPronosticsAvecEmpreinte(d)) {
        ecritsB[l.empreinte] = l.resultatOfficiel;
      }
    }
    expect(ecritsB, <String, String?>{
      for (final _Cas c in cas) 'ic2-${c.nom}': c.texte,
      for (final _Cas c in cas) 'ic2b-${c.nom}': c.texte,
    }, reason: '★ second chemin : chaque ligne porte le résultat de SA course');
  });

  // ═════════════════════════════════════════════════════════════════════════
  //  IC-3 — LA RÈGLE DE DÉCISION, EXERCÉE DIRECTEMENT
  // ═════════════════════════════════════════════════════════════════════════
  //
  //  Aucun test n'exerçait `ResolutionIdentitePmu.resolution`. La règle est
  //  éprouvée ici sur l'objet de PRODUCTION ; elle n'est pas reproduite.

  test('IC-3 — deux identités valides distinctes sous une même clé : refus de '
      'choisir, quel que soit l\'ordre des sources', () {
    final IdentiteCoursePmu a = cas[0].identite;
    final IdentiteCoursePmu b = cas[1].identite;

    ResolutionIdentitePmu r(List<IdentiteCoursePmu> ids,
        {bool contradictoire = false}) {
      final ResolutionIdentitePmu x = ResolutionIdentitePmu()
        ..motif = MotifRapprochementIdentite.resolueParContenu
        ..contradictoire = contradictoire;
      ids.forEach(x.identites.add);
      return x;
    }

    //   Deux identités VALIDES et DISTINCTES : aucune n'est rendue.
    for (final List<IdentiteCoursePmu> ordre in <List<IdentiteCoursePmu>>[
      <IdentiteCoursePmu>[a, b],
      <IdentiteCoursePmu>[b, a],
    ]) {
      final ({IdentiteCoursePmu? identite, MotifRapprochementIdentite motif})
          res = r(ordre).resolution;
      expect(res.identite, isNull,
          reason: '★ ordre ${ordre.map((IdentiteCoursePmu i) => i.courseKey)} : '
              'rendre la première serait une sélection ACCIDENTELLE');
      expect(res.motif, MotifRapprochementIdentite.ambigu);
    }

    //   Deux représentations de la MÊME course : ce n'est pas une ambiguïté.
    final ({IdentiteCoursePmu? identite, MotifRapprochementIdentite motif})
        meme = r(<IdentiteCoursePmu>[a, id(7, 14, j10)]).resolution;
    expect(meme.identite, a);
    expect(meme.motif, MotifRapprochementIdentite.resolueParContenu);

    //   Valide + source inexploitable : la contradiction l'emporte.
    final ({IdentiteCoursePmu? identite, MotifRapprochementIdentite motif})
        mixte = r(<IdentiteCoursePmu>[a], contradictoire: true).resolution;
    expect(mixte.identite, isNull);
    expect(mixte.motif, MotifRapprochementIdentite.contradictoire);

    //   Aucune identité exploitable.
    expect(r(<IdentiteCoursePmu>[], contradictoire: true).resolution.motif,
        MotifRapprochementIdentite.contradictoire);
    expect(r(<IdentiteCoursePmu>[]).resolution.identite, isNull);
    expect(r(<IdentiteCoursePmu>[]).resolution.motif,
        MotifRapprochementIdentite.invalide);
  });

  // ═════════════════════════════════════════════════════════════════════════
  //  IC-4 — VALIDE + INVALIDE, VALIDE + ABSENTE, DEUX INVALIDES
  // ═════════════════════════════════════════════════════════════════════════

  test('IC-4 — une source invalide ou absente ne produit aucune course et ne '
      'retire rien à une course valide', () async {
    final _Cas a = cas.first;

    //   Deux sources INVALIDES et une ABSENTE, seules.
    await insererPronostic('ic4-date', _contenu('7', '14', '2026-02-31'),
        '2026-12-10');
    await insererPronostic('ic4-zero', _contenu('0', '14', '2026-12-10'),
        '2026-12-10');
    await insererPronostic('ic4-absente',
        '{"format":"t0-v1","cle_course":"co_d77d1db067ebcbbc"}', '2026-12-10');

    final StatistiquesComparatives vide = StatistiquesComparatives(depot: depot);
    expect(await vide.construireIndexIdentites(), isEmpty,
        reason: '★ deux identités invalides et une absente : AUCUNE course '
            'candidate, aucune identité de remplacement');
    expect((await vide.resoudreIdentitePmu(_ci(a.identite))).motif,
        MotifRapprochementIdentite.introuvable);

    //   Une source VALIDE s'y ajoute.
    await insererPronostic('ic4-valide', _contenu('7', '14', '2026-12-10'),
        '2026-12-10');
    final StatistiquesComparatives st = StatistiquesComparatives(depot: depot);
    final Map<String, ResolutionIdentitePmu> index =
        await st.construireIndexIdentites();
    expect(index.keys.toList(), <String>[_ci(a.identite)],
        reason: '★ la seule course candidate est la course valide');
    final ({IdentiteCoursePmu? identite, MotifRapprochementIdentite motif})
        res = await st.resoudreIdentitePmu(_ci(a.identite));
    expect(res.identite, a.identite,
        reason: '★ les sources invalides ne sont rattachables à AUCUNE clé : '
            'elles ne rendent pas la course valide « contradictoire »');
    expect(res.motif, MotifRapprochementIdentite.resolueParContenu);
  });

  // ═════════════════════════════════════════════════════════════════════════
  //  IC-5 — PURGE : NI SUPPRESSION NI PROTECTION PAR UNE COURSE VOISINE
  // ═════════════════════════════════════════════════════════════════════════

  test('IC-5 — purge : l\'annulation d\'une course ne supprime pas ses '
      'voisines, et le résultat d\'une voisine ne la protège pas', () async {
    purge.injecterDependancesPourTest(depot: depot, s2: null, l0: null);
    final DateTime jour =
        DateTime.now().toUtc().subtract(const Duration(days: 100));
    final String d = _iso(jour);

    //   Trois pronostics du MÊME jour : R1C1, R2C1 (autre réunion), R1C2
    //   (autre course).
    for (final (int r, int c) in <(int, int)>[(1, 1), (2, 1), (1, 2)]) {
      await depot.insererPronostic(
          empreinte: 'ic5-R${r}C$c',
          contenu: _contenu('$r', '$c', d),
          dateCourse: d,
          cleCourse: 'co_ic5_R${r}C$c');
    }
    //   SEULE R1C1 est annulée ; SEULE R2C1 possède un résultat officiel.
    await depot.upsertCourse(
        id: 'co_${d}_R1C1',
        dateCourse: d,
        reunion: 1,
        course: 1,
        source: 'E10-02',
        hippodrome: 'TESTVILLE',
        statut: 'COURSE_ANNULEE');
    await publier(_Cas('R2C1', id(2, 1, DateTime(jour.year, jour.month, jour.day)),
        const <List<int>>[<int>[6], <int>[2], <int>[9]], 4.0));

    final RapportPurge r = await purge.executerPassage(
        mode: ModePurge.execution, respecterIntervalle: false);

    final List<String> restantes = <String>[
      for (final PronosticConserve l
          in await depot.chargerPronosticsAvecEmpreinte(d))
        l.empreinte,
    ]..sort();
    expect(restantes, <String>['ic5-R1C2', 'ic5-R2C1'],
        reason: '★ seule la course RÉELLEMENT annulée est supprimée : ni '
            'R2C1 (même numéro de course), ni R1C2 (même réunion)');
    expect(r.supprimes, 1);
    expect(r.parMotif['preuveAbsencePubliee'], 1,
        reason: '★ le résultat de R2C1 ne protège PAS R1C1');
    expect(r.parMotif['resultatLocalPresent'], 1,
        reason: '★ R2C1 est conservée par SON résultat');
    expect(r.parMotif['absenceDePreuve'], 1,
        reason: '★ R1C2 est conservée faute de preuve : l\'annulation de '
            'R1C1 ne vaut pas pour elle');
  });
}
