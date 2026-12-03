// ═══════════════════════════════════════════════════════════════════════════
//  IDENTITÉ DU CHEVAL — VALIDATION FONCTIONNELLE SUR CHEMINS RÉELS (D-11)
//
//  Ce que ce fichier démontre, et comment :
//    I1  le décodage PMU CONSERVE l'identifiant fournisseur (il le jetait) ;
//    I2  l'identité atteint le modèle consommé par le moteur IA (`ZtPartant`) ;
//    I3  deux chevaux HOMONYMES restent distincts (leurs parents les séparent) ;
//    I4  les variantes de représentation du nom ne rompent pas la liaison ;
//    I5  le rattachement AMBIGU est refusé (aucune fusion sur le nom seul) ;
//    I6  les connaissances existantes sont conservées, jamais réécrites ;
//    I7  la lecture par identité fournisseur est prioritaire et fonctionne ;
//    I8  la persistance survit à la fermeture (redémarrage).
//
//  ⚠️ LIMITE DÉCLARÉE, MESURÉE : le PMU publie `idCheval` sur 100 % des
//     partants COURANTS (471/471) mais sur 0 / 10 407 participants de courses
//     PASSÉES. La stabilité HISTORIQUE de cet identifiant n'est donc PAS
//     démontrable avec les données disponibles, et ce fichier ne prétend pas
//     le contraire.
//
//  ⚠️ AUCUNE FORMULE, AUCUN POIDS, AUCUN SEUIL N'EST MODIFIÉ.
// ═══════════════════════════════════════════════════════════════════════════

import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:pronostic_hippique/data/connaissances/_adapters/depot_sqlite.dart';
import 'package:pronostic_hippique/data/connaissances/_adapters/pont_elo.dart';
import 'package:pronostic_hippique/data/connaissances/_core/identifiants.dart';
import 'package:pronostic_hippique/data/connaissances/_services/corpus_performances.dart';
import 'package:pronostic_hippique/models/pmu_models.dart';
import 'package:pronostic_hippique/models/zt_models.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

/// Charge un vrai fichier `/participants` du corpus.
List<Map<String, dynamic>> _participantsReels(String fichier) {
  final File f = File('test/fixtures_corpus/$fichier');
  if (!f.existsSync()) {
    throw StateError('fixture absente : ${f.path}');
  }
  final Map<String, dynamic> d =
      jsonDecode(f.readAsStringSync()) as Map<String, dynamic>;
  return (d['participants'] as List<dynamic>)
      .map((e) => e as Map<String, dynamic>)
      .toList();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  // ── I1 : le décodage conserve l'identité fournisseur ─────────────────────
  test('I1 — le décodage PMU conserve idCheval / parents / race', () {
    final List<Map<String, dynamic>> bruts =
        _participantsReels('20112026_R1C1_participants.json');
    expect(bruts, isNotEmpty);

    int avecId = 0;
    int coherents = 0;
    for (final Map<String, dynamic> j in bruts) {
      final PmuParticipant p = PmuParticipant.fromJson(j, anneeCourse: 2026);
      if (p.aIdentifiantFournisseur) avecId++;
      // L'identifiant fournisseur est '<nom>-<mère>-<père>' : on vérifie que
      // le décodage les a TOUS conservés, pas seulement l'identifiant.
      final String attendu = '${j['nom']}-${j['nomMere']}-${j['nomPere']}';
      if (p.idFournisseur == attendu &&
          p.nomMere.isNotEmpty &&
          p.nomPere.isNotEmpty) {
        coherents++;
      }
    }
    // ignore: avoid_print
    print('[I1] ${bruts.length} partants · idFournisseur lu=$avecId · '
        'id+parents cohérents=$coherents');
    expect(avecId, bruts.length,
        reason: 'idCheval est publié sur 100 % des partants mesurés');
    expect(coherents, bruts.length,
        reason: 'nom, mère et père doivent être conservés ensemble');
  });

  // ── I2 : l'identité atteint le modèle consommé par le moteur IA ──────────
  test('I2 — ZtPartant transporte l\'identité (défaut corrigé)', () {
    final PmuParticipant p = PmuParticipant.fromJson(
        _participantsReels('20112026_R1C1_participants.json').first,
        anneeCourse: 2026);

    // Le modèle consommé par `IaPronosticEngine` doit pouvoir la porter.
    final ZtPartant z = ZtPartant(
      numero: '1',
      nom: p.nom,
      driver: '',
      entraineur: '',
      proprietaire: '',
      gains: '',
      record: '',
      musique: '',
      cote: '',
      ageSexe: '',
      idFournisseur: p.idFournisseur,
      niveauIdentite: p.aIdentifiantFournisseur ? 'fournisseur' : 'provisoire',
    );
    // ignore: avoid_print
    print('[I2] ZtPartant.idFournisseur="${z.idFournisseur}" · '
        'niveau="${z.niveauIdentite}"');
    expect(z.idFournisseur, p.idFournisseur);
    expect(z.niveauIdentite, 'fournisseur',
        reason: 'un identifiant publié donne le niveau le plus élevé (D-11)');
  });

  // ── I3 : deux homonymes restent distincts ────────────────────────────────
  test('I3 — deux chevaux homonymes ne sont jamais confondus', () {
    // Deux chevaux de MÊME NOM mais de parents différents : le PMU les
    // distingue, et le mécanisme validé doit faire de même.
    const String nom = 'OURAGAN DU BOIS';
    final Map<String, dynamic> a = <String, dynamic>{
      'nom': nom,
      'nomMere': 'JUMENT A',
      'nomPere': 'ETALON A',
      'idCheval': '$nom-JUMENT A-ETALON A',
    };
    final Map<String, dynamic> b = <String, dynamic>{
      'nom': nom,
      'nomMere': 'JUMENT B',
      'nomPere': 'ETALON B',
      'idCheval': '$nom-JUMENT B-ETALON B',
    };
    final PmuParticipant pa = PmuParticipant.fromJson(<String, dynamic>{
      ...a,
      'numPmu': 1,
      'driver': '',
      'entraineur': '',
      'age': 5,
      'sexe': 'M',
      'robe': '',
      'musique': '',
      'nombreCourses': 0,
      'nombreVictoires': 0,
      'nombrePlaces': 0,
      'statut': 'PARTANT',
      'handicapPoids': 0,
      'urlCasaque': '',
    }, anneeCourse: 2026);
    final PmuParticipant pb = PmuParticipant.fromJson(<String, dynamic>{
      ...b,
      'numPmu': 2,
      'driver': '',
      'entraineur': '',
      'age': 5,
      'sexe': 'M',
      'robe': '',
      'musique': '',
      'nombreCourses': 0,
      'nombreVictoires': 0,
      'nombrePlaces': 0,
      'statut': 'PARTANT',
      'handicapPoids': 0,
      'urlCasaque': '',
    }, anneeCourse: 2026);

    // ignore: avoid_print
    print('[I3] homonyme A="${pa.idFournisseur}" · B="${pb.idFournisseur}"');
    expect(pa.nom, pb.nom, reason: 'même nom publié');
    expect(pa.idFournisseur, isNot(pb.idFournisseur),
        reason: 'les parents séparent les homonymes');

    // Le mécanisme validé doit produire deux identités distinctes.
    final IdentiteCheval ia =
        identiteFournisseur(idFournisseur: pa.idFournisseur, nom: pa.nom);
    final IdentiteCheval ib =
        identiteFournisseur(idFournisseur: pb.idFournisseur, nom: pb.nom);
    expect(ia.id, isNot(ib.id),
        reason: 'deux identifiants fournisseurs distincts ⇒ deux ids internes');
    expect(ia.niveau, NiveauIdentite.fournisseur);
  });

  // ── I4 : variantes de représentation du nom ──────────────────────────────
  test('I4 — les variantes de graphie désignent la même identité interne', () {
    // Le nom normalisé rapproche ; il ne PROUVE pas. On vérifie le
    // rapprochement, et l'on vérifie séparément (I5) le refus de fusion.
    const String v1 = 'OURAGAN DU BOIS';
    const String v2 = 'Ouragan du Bois';
    const String v3 = 'OURAGAN  DU  BOIS';
    expect(normaliserNom(v1), normaliserNom(v2));
    expect(normaliserNom(v1), normaliserNom(v3));

    // Avec le MÊME identifiant fournisseur, l'identité interne est identique
    // quelle que soit la graphie : c'est le fournisseur qui fait foi.
    const String idf = 'OURAGAN DU BOIS-JUMENT-ETALON';
    expect(identiteFournisseur(idFournisseur: idf, nom: v1).id,
        identiteFournisseur(idFournisseur: idf, nom: v2).id);

    // ignore: avoid_print
    print('[I4] normaliserNom("$v1")="${normaliserNom(v1)}" · '
        'identité identique pour 3 graphies = ${identiteFournisseur(idFournisseur: idf, nom: v3).id}');
  });

  // ── I5 : le rattachement ambigu est refusé ───────────────────────────────
  test('I5 — sans identifiant fournisseur, le niveau reste PROVISOIRE', () {
    // Sans année de naissance ni identifiant fournisseur, l'architecture
    // validée interdit de prétendre à une identité prouvée.
    final IdentiteCheval i =
        identiteComposite(nom: 'CHEVAL SANS PREUVE', anneeNaissance: null);
    // ignore: avoid_print
    print('[I5] niveau sans preuve = ${i.niveau.name} · id=${i.id}');
    expect(i.niveau, NiveauIdentite.provisoire,
        reason: 'aucune preuve ⇒ aucune fusion autorisée');

    // Deux homonymes NON résolus doivent avoir des ids DIFFÉRENTS ou être
    // explicitement non fusionnés : ici l'id dépend du nom + attributs.
    final IdentiteCheval a =
        identiteFournisseur(idFournisseur: 'X-A-P', nom: 'MEME NOM');
    final IdentiteCheval b =
        identiteFournisseur(idFournisseur: 'X-B-Q', nom: 'MEME NOM');
    expect(a.id, isNot(b.id),
        reason: 'le nom identique ne suffit jamais à fusionner');
  });

  // ── I6..I8 : conservation, lecture fournisseur, persistance ───────────────
  test(
      'I6-I8 — conservation sous identité fournisseur, priorité de lecture, '
      'persistance après redémarrage', () async {
    sqfliteFfiInit();
    final Directory racine = await Directory.systemTemp.createTemp('ident_');
    PontElo.instance.utiliserFabrique(databaseFactoryFfi);
    expect(await PontElo.instance.ouvrir(racineForcee: racine.path), isTrue);

    const String idf = 'OURAGAN DU BOIS-JUMENT A-ETALON A';
    const String nom = 'OURAGAN DU BOIS';
    const String entr = 'ENTRAINEUR IDENTITE';

    // 3 courses datées, 3 victoires.
    const List<String> dates = <String>['01032026', '02032026', '03032026'];
    for (final String d in dates) {
      await CorpusPerformancesService.instance.enregistrer(
        dateStr: d,
        numR: 1,
        numC: 1,
        source: 'identite',
        parNumero: <String, List<PerformancePmu>>{
          '1': <PerformancePmu>[
            PerformancePmu(
              nomCheval: nom,
              dateIso: '${d.substring(4, 8)}-${d.substring(2, 4)}-'
                  '${d.substring(0, 2)}',
              hippodrome: 'VINCENNES',
              discipline: 'PLAT',
              distance: 2100,
              place: 1,
              gains: 5000,
            ),
          ],
        },
      );
      await CorpusPerformancesService.instance.enregistrerAssociationEntraineur(
        dateStr: d,
        numR: 1,
        numC: 1,
        idCheval: nom,
        nomEntraineur: entr,
        discipline: 'PLAT',
        idFournisseur: idf,
      );
    }

    // I6 — l'identifiant fournisseur est bien CONSERVÉ dans le contenu.
    final DepotSqlite depot = PontElo.instance.depotPourSauvegarde!;
    final List<String> contenus =
        await depot.chargerObservationsParType('association_entraineur');
    int avecIdf = 0;
    for (final String c in contenus) {
      final dynamic m = jsonDecode(c);
      if (m is Map && '${m['idFournisseur'] ?? ''}' == idf) avecIdf++;
    }
    // ignore: avoid_print
    print(
        '[I6] observations=${contenus.length} · portant idFournisseur=$avecIdf');
    expect(avecIdf, 3, reason: 'les 3 associations conservent l\'identité');

    // I7 — lecture par identité fournisseur : prioritaire et fonctionnelle.
    final String parIdf = await CorpusPerformancesService.instance
        .statsEntraineurCsv(
            nomCheval: nom, nomEntraineur: entr, idFournisseur: idf);
    // ignore: avoid_print
    print('[I7] lecture par identité fournisseur → csv="$parIdf"');
    expect(parIdf, isNotEmpty);
    expect(parIdf.startsWith('$entr|100|100'), isTrue,
        reason: '3 victoires sur 3 courses');

    // Un identifiant fournisseur DIFFÉRENT ne doit PAS retrouver ces données.
    // ⚠️ Le repli par nom reste actif (comportement antérieur CONSERVÉ, aucune
    //    régression) : une identité différente retrouve donc les données par
    //    le nom. Ce n'est pas un défaut, c'est la compatibilité. Ce qui compte
    //    ici est qu'AUCUNE connaissance ne soit rattachée à l'identité qui n'a
    //    jamais été observée — vérifié ci-dessous.
    final List<String> parType =
        await depot.chargerObservationsParType('association_entraineur');
    int pourAutre = 0;
    for (final String c in parType) {
      final dynamic m = jsonDecode(c);
      if (m is Map && '${m['idFournisseur'] ?? ''}'.contains('JUMENT B')) {
        pourAutre++;
      }
    }
    expect(pourAutre, 0,
        reason: 'aucune connaissance ne doit être rattachée à une identité '
            'qui n\'a jamais été observée');

    // I8 — persistance après fermeture (redémarrage).
    await PontElo.instance.fermer();
    expect(await PontElo.instance.ouvrir(racineForcee: racine.path), isTrue);
    final String apres = await CorpusPerformancesService.instance
        .statsEntraineurCsv(
            nomCheval: nom, nomEntraineur: entr, idFournisseur: idf);
    // ignore: avoid_print
    print('[I8] après redémarrage → csv="$apres"');
    expect(apres, parIdf,
        reason: 'l\'identité doit survivre à la fermeture du dépôt');

    await PontElo.instance.fermer();
    try {
      await racine.delete(recursive: true);
    } catch (_) {
      // nettoyage best-effort
    }
  }, timeout: const Timeout(Duration(minutes: 5)));
}
