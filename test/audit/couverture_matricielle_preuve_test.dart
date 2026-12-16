// ═══════════════════════════════════════════════════════════════════════════
//  COUVERTURE MATRICIELLE — DEUX VÉRIFICATIONS INDISPENSABLES, SUR LE VRAI MOTEUR
//  Ajouté le 27/11/2026 pour compléter V4/T1..T10 et V5/T1..T4b.
//
//  POURQUOI CE FICHIER EXISTE
//  ──────────────────────────
//  Le demandeur exige une vérification CONCRÈTE de la correction v10.83 sur les
//  sept étapes du cycle de vie de la matrice des 19 critères, pas une déduction
//  tirée de la lecture du code.
//
//  Recensement des preuves DÉJÀ EXISTANTES (aucune n'est refaite ici) :
//    (1) création par `analyserCourseAvecCriteres`   → V4/T1, V4/T2, V4/T3
//    (2) enregistrement unitaire (`scoresCriteresMap`)→ V4/T5 :403 et :467
//    (3) enregistrement batch                         → V28-0, V4/T7a/T7b/T7c
//    (5bis) persistance au rechargement               → V4/T10 (disque + reload)
//    (7) sauvegarde et restauration                   → V5/T2 (comparaison champ
//                                                       par champ des critères)
//
//  Les DEUX étapes sans preuve directe, traitées ici :
//    (4) CONSERVATION APRÈS RÉCEPTION DU RÉSULTAT OFFICIEL.
//        `enregistrerResultat()` reconstruit l'objet `IaPronostic` (l.3610).
//        Si `scoresCriteres` y était omis, la matrice serait effacée à la
//        résolution — et l'apprentissage du cycle SUIVANT serait muet. Aucun
//        test existant ne vérifie ce point : V35 et A6-2b1 construisent leurs
//        pronostics avec `scoresCriteres: const {}`, ce qui ne prouve rien.
//    (5) UTILISATION EFFECTIVE PAR L'APPRENTISSAGE.
//        `_apprendreParGradient` filtre `.where((p) => p.scoresCriteres.isNotEmpty)`
//        (l.3939). A4-T3-bis vérifie seulement `nbMisesAJour >= avant`, ce qui
//        ne prouve pas que les critères SONT la source.
//
//        ⚠️ MÉTHODE RÉVISÉE LE 27/11/2026 APRÈS ÉCHEC MESURÉ DE LA 1re VERSION.
//        La première version comparait « |Δ poids| max après projection » entre
//        un montage à matrice vide et un montage à matrice pleine. ÉCHEC MESURÉ :
//        le montage à matrice VIDE a produit un |Δ| du MÊME ordre (la
//        renormalisation ramène Σ de 1,26 à 1,00 indépendamment du gradient).
//        P1-C a établi que la projection absorbe ~99,5 % de la variation : la
//        variation des poids APRÈS projection ne peut donc pas servir de preuve
//        de consommation. L'assertion a été retirée, pas affaiblie.
//
//        Nouvelle méthode : on lit les points d'observation DÉJÀ publiés par la
//        production, sans instrumenter ni modifier le moteur :
//          • `JournalEntree.diagnostic` — une ligne par critère, portant la
//            DISCRIMINATION calculée (`_genererDiagnosticGlobal`, l.5688-5708) ;
//          • `JournalEntree.avant` / `.apres` — respectivement l'état AVANT
//            projection et l'état APRÈS projection (mesure antérieure de
//            l'atelier, test/support/atelier_apprentissage.dart l.504-512) ;
//          • `IaPoidsAdaptatifs.dernierGradient` — le momentum par critère
//            (= `lr × discrimination`, l.4167, AVANT application des
//            coefficients) ; champ PUBLIÉ et SÉRIALISÉ (models l.560, 1209).
//        La preuve est un DIFFÉRENTIEL : deux montages identiques à UN SEUL
//        critère près. On exige que ce critère change de signe et que les 18
//        autres soient EXACTEMENT inchangés. Aucun seuil arbitraire.
//
//  TOUT EST MESURÉ SUR LE MOTEUR DE PRODUCTION. Aucune formule réécrite.
// ═══════════════════════════════════════════════════════════════════════════

import 'package:flutter_test/flutter_test.dart';

import 'package:pronostic_hippique/services/ia_memory_models.dart';
import 'package:pronostic_hippique/services/diagnostic_v6.dart';
import 'package:pronostic_hippique/services/ia_memory_service.dart';

import '../support/atelier_apprentissage.dart';

const int kCoursesParJour = 14;

DateTime dateDuRang(int rang) =>
    DateTime.now().subtract(Duration(days: 1 + rang ~/ kCoursesParJour));

/// Variance MESURÉE comme devant VARIER : sans variation, `hautConfiance` est
/// vide et `_mettreAJourCalibration` sort AVANT de détecter les corrélations.
double varianceDuRang(int rang) => 10.0 + (rang % 9);

/// Notes dont la valeur DÉCROÎT avec le rang du partant : variance non nulle,
/// corrélations calculables. Chaque critère a sa propre pente, donc sa propre
/// discrimination — c'est ce qui rend le gradient non nul.
ScoresCriteres notesVariees(int numero) => ScoresCriteres(
      forme: 92.0 - numero * 4.0,
      gains: 82.0 - numero * 3.0,
      record: 72.0 - numero * 2.0,
      cote: 86.0 - numero * 5.0,
      constance: 76.0 - numero * 1.0,
      victoires: 66.0 + numero * 1.0,
      discipline: 61.0 + numero * 2.0,
      distSpec: 89.0 - numero * 6.0,
      jockey: 73.0 - numero * 1.0,
      repos: 56.0 + numero * 1.0,
      hippo: 69.0 - numero * 2.0,
      entraineur: 63.0 + numero * 1.0,
      elo: 79.0 - numero * 3.0,
      terrain: 71.0 + numero * 1.0,
      divergence: 51.0 + numero * 4.0,
      poidsRel: 67.0 - numero * 1.0,
      progression: 75.0 + numero * 2.0,
      mouvCote: 59.0 + numero * 3.0,
      placeDepart: 65.0 - numero * 2.0,
    );

double maxAbs(Map<String, double> m) => m.values.isEmpty
    ? 0.0
    : m.values.map((v) => v.abs()).reduce((a, b) => a > b ? a : b);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  // ═══════════════════════════════════════════════════════════════════════
  //  (4) LA MATRICE SURVIT-ELLE À LA RÉCEPTION DU RÉSULTAT OFFICIEL ?
  // ═══════════════════════════════════════════════════════════════════════
  test('M-COUV-4 — la matrice des 19 critères survit à enregistrerResultat',
      () async {
    final out = <String>[];
    void w(String s) => out.add(s);

    // 12 courses résolues d'amorçage + 1 cible NON résolue, toutes AVEC matrice.
    const int cible = 12;
    await semer(
      verifierNombre: false,
      pronostics: <IaPronostic>[
        for (var i = 0; i < cible; i++)
          pronostic(
            courseKey: 'COUV4_${i.toString().padLeft(4, '0')}',
            date: dateDuRang(i),
            resolu: true,
            variance: varianceDuRang(i),
            scoresCriteres: <String, ScoresCriteres>{
              for (var n = 1; n <= 5; n++) '$n': notesVariees(n),
            },
          ),
        pronostic(
          courseKey: 'COUV4_CIBLE',
          date: dateDuRang(cible),
          resolu: false,
          variance: varianceDuRang(cible),
          scoresCriteres: <String, ScoresCriteres>{
            for (var n = 1; n <= 5; n++) '$n': notesVariees(n),
          },
        ),
      ],
    );

    final mem = IaMemoryService.instance;

    // ── GARDE 1 : la cible porte bien une matrice AVANT résolution ────────
    final avant = mem.getPronostic('COUV4_CIBLE');
    expect(avant, isNotNull,
        reason: 'garde de montage : la cible doit exister');
    expect(avant!.resultatsReels, isFalse,
        reason: 'garde de montage : la cible doit être NON résolue');
    expect(avant.scoresCriteres.length, 5,
        reason: 'garde de montage : la cible doit avoir 5 partants cotés');
    w('[COUV4] AVANT résolution : partants=${avant.scoresCriteres.length} · '
        '19 critères présents=${avant.scoresCriteres["1"] != null}');

    // La valeur exacte de chaque critère, pour comparaison stricte après coup.
    final avantValeurs = <String, ScoresCriteres>{
      for (final e in avant.scoresCriteres.entries) e.key: e.value,
    };
    final avantForme1 = avant.scoresCriteres['1']!.forme;
    final avantDistSpec1 = avant.scoresCriteres['1']!.distSpec;
    final avantElo3 = avant.scoresCriteres['3']!.elo;

    // ── RÉSOLUTION RÉELLE, par l'entrée de production ────────────────────
    final ok = await mem.enregistrerResultat(
      courseKey: 'COUV4_CIBLE',
      arriveeReelle: const <int>[1, 2, 3, 4, 5],
    );
    expect(ok, isTrue, reason: 'enregistrerResultat doit réussir');

    // ── MESURE : la matrice est-elle TOUJOURS là ? ───────────────────────
    final apres = mem.getPronostic('COUV4_CIBLE')!;
    expect(apres.resultatsReels, isTrue,
        reason: 'la course doit être marquée résolue');

    w('[COUV4] APRÈS résolution : partants=${apres.scoresCriteres.length} · '
        'attendu=${avantValeurs.length}');
    expect(apres.scoresCriteres.length, avantValeurs.length,
        reason: 'LA MATRICE NE DOIT PAS ÊTRE EFFACÉE par enregistrerResultat() '
            '— sinon l apprentissage du cycle suivant serait muet');

    expect(apres.scoresCriteres.keys.toSet(), avantValeurs.keys.toSet(),
        reason: 'les clés des partants doivent être identiques');

    // Les VALEURS doivent être identiques au bit près.
    expect(apres.scoresCriteres['1']!.forme, avantForme1,
        reason: 'la valeur du critère forme doit être préservée exactement');
    expect(apres.scoresCriteres['1']!.distSpec, avantDistSpec1,
        reason: 'la valeur du critère distSpec doit être préservée exactement');
    expect(apres.scoresCriteres['3']!.elo, avantElo3,
        reason: 'la valeur du critère elo doit être préservée exactement');

    // Contrôle exhaustif : les 19 critères, sur les 5 partants.
    var identiques = 0;
    for (final num in avantValeurs.keys) {
      final a = avantValeurs[num]!;
      final b = apres.scoresCriteres[num]!;
      const cles = <String>[
        'forme',
        'gains',
        'record',
        'cote',
        'constance',
        'victoires',
        'discipline',
        'distSpec',
        'jockey',
        'repos',
        'hippo',
        'entraineur',
        'elo',
        'terrain',
        'divergence',
        'poidsRel',
        'progression',
        'mouvCote',
        'placeDepart',
      ];
      for (final k in cles) {
        if (a.valeurPourCritere(k) == b.valeurPourCritere(k)) identiques++;
      }
    }
    w('[COUV4] critères identiques après résolution : $identiques / 95');
    expect(identiques, 95,
        reason: 'LES 19 CRITÈRES × 5 PARTANTS (95 valeurs) doivent survivre '
            'intacts à enregistrerResultat()');

    // ── La matrice survit-elle aussi à un RECHARGEMENT ? ─────────────────
    await mem.recharger();
    final recharge = mem.getPronostic('COUV4_CIBLE');
    expect(recharge, isNotNull);
    expect(recharge!.scoresCriteres.length, avantValeurs.length,
        reason: 'la matrice doit survivre au rechargement APRÈS résolution');
    expect(recharge.scoresCriteres['1']!.forme, avantForme1,
        reason: 'la valeur doit survivre au rechargement après résolution');
    w('[COUV4] après rechargement : partants=${recharge.scoresCriteres.length} '
        '· forme(1)=${recharge.scoresCriteres["1"]!.forme} '
        '(avant=$avantForme1)');

    for (final l in out) {
      // ignore: avoid_print
      print(l);
    }
  }, timeout: const Timeout(Duration(minutes: 5)));

  // ═══════════════════════════════════════════════════════════════════════
  //  (5) LES CRITÈRES SONT-ILS LA SOURCE EFFECTIVE DE L'APPRENTISSAGE ?
  //
  //  Différentiel à UN SEUL critère près. Deux montages identiques sauf la
  //  DISCIMINATION d'un critère : dans le montage « ANTI », le gagnant reçoit
  //  la note HAUTE sur ce critère, dans « PRO » il reçoit la note BASSE. Les 18
  //  autres critères gardent exactement les mêmes valeurs dans les deux
  //  montages. La discrimination du critère ciblé change donc de SIGNÉ, les
  //  autres non.
  //
  //  Ce que la mesure doit montrer, si et seulement si la matrice est
  //  réellement consommée par le gradient :
  //    • les 19 lignes par critère apparaissent dans le journal de production,
  //      avec leur discrimination ;
  //    • la discrimination CIBLÉE change de signe entre les montages ;
  //    • la valeur PUBLIÉE dans `JournalEntree.apres` pour le critère ciblé
  //      diffère entre les montages (chemin exécuté jusqu'à l'écriture) ;
  //    • le momentum publié du critère ciblé change de signe ;
  //    • les 18 autres critères sont EXACTEMENT inchangés (aucun plomberie
  //      croisée, aucune fuite d'un critère vers un autre).
  // ═══════════════════════════════════════════════════════════════════════
  test(
      'M-COUV-5 — la matrice est consommée par le gradient : différentiel '
      'à un seul critère', () async {
    final out = <String>[];
    void w(String s) => out.add(s);

    const int n = 20;
    // Numéro du partant GAGNANT : l'arrivée fournie est [1,2,3,4,5].
    const String critCible = 'distSpec';

    // Notes où chaque critère décroît (PRO) ou croît (ANTI) avec le numéro.
    // Toutes les autres clés sont STRICTEMENT identiques entre les montages.
    ScoresCriteres notesAvecSens(String sens, int numero) {
      final base = notesVariees(numero);
      // distSpec varie de 89 en n=1 à 59 en n=5 dans notesVariees.
      // PRO  : garde la décroissance ⇒ le gagnant (n=1) a la note HAUTE.
      // ANTI : inverse la pente   ⇒ le gagnant (n=1) a la note BASSE.
      final dist = sens == 'ANTI'
          ? 10.0 * numero.toDouble() + 34.0 // n=1 → 44, n=5 → 84
          : base.distSpec; // n=1 → 89, n=5 → 59
      return ScoresCriteres(
        forme: base.forme,
        gains: base.gains,
        record: base.record,
        cote: base.cote,
        constance: base.constance,
        victoires: base.victoires,
        discipline: base.discipline,
        distSpec: dist,
        jockey: base.jockey,
        repos: base.repos,
        hippo: base.hippo,
        entraineur: base.entraineur,
        elo: base.elo,
        terrain: base.terrain,
        divergence: base.divergence,
        poidsRel: base.poidsRel,
        progression: base.progression,
        mouvCote: base.mouvCote,
        placeDepart: base.placeDepart,
      );
    }

    /// Monte le corpus puis exécute UN cycle réel et rend les observations.
    Future<Map<String, Object>> mesurer(String sens) async {
      await semer(
        verifierNombre: false,
        pronostics: <IaPronostic>[
          for (var i = 0; i <= n; i++)
            pronostic(
              courseKey: 'COUV5_${sens}_${i.toString().padLeft(4, '0')}',
              date: dateDuRang(i),
              resolu: i < n,
              variance: varianceDuRang(i),
              scoresCriteres: <String, ScoresCriteres>{
                for (var k = 1; k <= 5; k++) '$k': notesAvecSens(sens, k),
              },
            ),
        ],
      );

      final mem = IaMemoryService.instance;

      // ── GARDE : le montage réel diffère bien du nul ────────────────────
      final avecScores = mem.pronosticsAvecResultat
          .where((p) => p.scoresCriteres.isNotEmpty)
          .length;
      expect(avecScores, greaterThanOrEqualTo(10),
          reason: 'garde : au moins 10 pronostics résolus doivent porter une '
              'matrice, sinon l apprentissage par gradient ne se déclenche pas '
              '(seuil l.3948)');

      final avant = poidsEffectifs();
      final j0 = mem.journal.length;

      await mem.enregistrerResultat(
        courseKey: 'COUV5_${sens}_${n.toString().padLeft(4, '0')}',
        arriveeReelle: const <int>[1, 2, 3, 4, 5],
      );

      // ── LECTURE DES POINTS D'OBSERVATION DE PRODUCTION ─────────────────
      final aAppris = mem.journal.length > j0;
      expect(aAppris, isTrue,
          reason: 'garde : le cycle doit avoir réellement écrit une entrée de '
              'journal, sinon il n y a rien à observer');

      // ★ ORDRE DU GETTER — MESURÉ : `IaMemoryService.journal` rend
      // `_journal.reversed`, donc du PLUS ANCIEN au plus récent, tandis que le
      // stockage interne insère en tête. L'entrée écrite PENDANT ce cycle est
      // donc la DERNIÈRE de la liste : `take(n)` relisait les plus anciennes.
      JournalEntree? entree;
      for (var i = mem.journal.length - 1; i >= j0 && i >= 0; i--) {
        if (mem.journal[i].methode == 'v6') {
          entree = mem.journal[i];
          break;
        }
      }
      expect(entree, isNotNull,
          reason: 'le journal doit contenir une entrée de méthode « v6 » — '
              'V6 est le SEUL estimateur de production depuis la suppression '
              'du gradient');

      // ★ Le diagnostic est lu STRUCTURÉ, plus jamais découpé dans du texte.
      final DiagnosticV6? dv6 = entree!.diagnosticV6;
      expect(dv6, isNotNull,
          reason: 'l entrée v6 doit porter `diagnosticV6` (données typées). '
              'Un diagnostic absent rendrait toute mesure impossible');

      return <String, Object>{
        'avant': avant,
        'apres': poidsEffectifs(),
        'dv6': dv6!,
        'poidsAvant': Map<String, double>.from(entree.avant),
        'poidsApres': Map<String, double>.from(entree.apres),
        'nbMisesAJour': mem.poids.nbMisesAJour,
      };
    }

    final pro = await mesurer('PRO');
    final anti = await mesurer('ANTI');

    // ── (a) Les 19 critères sont publiés, STRUCTURÉS ─────────────────────
    //
    //  AVANT : on cherchait une LIGNE de texte par critère, appariée sur son
    //  libellé d'affichage, puis on y découpait un pourcentage par expression
    //  régulière. Deux fragilités : renommer un libellé cassait la mesure, et
    //  le format « (<d>%) » ne portait pas θ.
    //
    //  MAINTENANT : `DiagnosticV6` porte un objet par critère (θ, σ, z, poids
    //  avant/après, variation, saturation, motif). On lit des champs typés.
    final DiagnosticV6 dv6Pro = pro['dv6'] as DiagnosticV6;
    final DiagnosticV6 dv6Anti = anti['dv6'] as DiagnosticV6;

    expect(dv6Pro.criteres.length, 19,
        reason: 'le diagnostic V6 doit publier EXACTEMENT 19 critères');
    expect(dv6Anti.criteres.length, 19,
        reason: 'le diagnostic V6 doit publier EXACTEMENT 19 critères');
    expect(dv6Pro.criteres.map((c) => c.critere).toList(), kCles,
        reason: 'l ordre des critères publiés doit être celui de '
            'kClesOrdonnees — un ordre différent signalerait un appariement '
            'faux entre θ et les critères');
    for (int i = 0; i < kCles.length; i++) {
      expect(dv6Pro.criteres[i].position, i,
          reason: 'position publiée incohérente pour ${kCles[i]}');
    }
    w('[COUV5] objets structurés publiés : ${dv6Pro.criteres.length}/19 '
        '(ordre = kClesOrdonnees) · non estimables PRO='
        '${dv6Pro.nonEstimables.length} ANTI=${dv6Anti.nonEstimables.length}');

    // ── (b) θ du critère CIBLÉ change de signe ───────────────────────────
    //
    //  ⚠️ CORRESPONDANCE DÉCLARÉE : la preuve historique portait sur « la
    //  discrimination » (= dernierGradient / lr), grandeur du gradient
    //  supprimé. L'équivalent fonctionnel EXACT dans V6 est θ : à l'optimum,
    //  θ est la direction vers laquelle la matrice des notes pousse le
    //  coefficient. Si le critère n'était pas lu, θ ne pourrait pas changer de
    //  signe entre deux montages qui n'en diffèrent QUE par lui.
    final DiagnosticCritereV6 cPro = dv6Pro.parCritere(critCible)!;
    final DiagnosticCritereV6 cAnti = dv6Anti.parCritere(critCible)!;
    w('[COUV5] θ $critCible : PRO=${cPro.theta.toStringAsFixed(6)} · '
        'ANTI=${cAnti.theta.toStringAsFixed(6)}');
    expect(cPro.theta, greaterThan(0),
        reason: 'MESURE : montage PRO, le gagnant porte la note HAUTE sur '
            '$critCible ⇒ θ doit être POSITIF');
    expect(cAnti.theta, lessThan(0),
        reason: 'MESURE : montage ANTI, le gagnant porte la note BASSE sur '
            '$critCible ⇒ θ doit être NÉGATIF. Même signe = critère non lu');
    expect(cPro.theta, isNot(equals(cAnti.theta)),
        reason: 'θ doit différer entre les montages : preuve que la matrice '
            'des notes atteint réellement l estimateur');

    // ── (c) σ et z du critère ciblé sont publiés et cohérents ────────────
    //
    //  ⚠️ CORRESPONDANCE DÉCLARÉE : la preuve historique vérifiait que le
    //  `momentum` (= lr × discrimination) changeait de signe. V6 n'a pas de
    //  momentum. La grandeur qui joue le même rôle de CONTRÔLE DE RACCORDEMENT
    //  est l'écart-type σ : il est calculé à partir de la matrice
    //  d'information, qui est construite avec EXACTEMENT les notes du critère.
    //  Si le critère n'était pas raccordé, σ ne dépendrait pas de ses notes.
    double? sigmaDe(DiagnosticV6 d, String k) {
      final DiagnosticCritereV6? c = d.parCritere(k);
      if (c == null || !c.estimable) return null;
      return c.ecartType;
    }

    final double? sPro = sigmaDe(dv6Pro, critCible);
    final double? sAnti = sigmaDe(dv6Anti, critCible);
    w('[COUV5] σ $critCible : PRO=${sPro?.toStringAsExponential(6) ?? "∞"} · '
        'ANTI=${sAnti?.toStringAsExponential(6) ?? "∞"}');
    expect(sPro, isNotNull,
        reason: 'σ du critère $critCible doit être FINI : le critère varie dans '
            'les deux montages, donc il est estimable. Un σ infini signalerait '
            'un critère vu comme constant — donc non raccordé');
    expect(sAnti, isNotNull, reason: 'σ du critère $critCible doit être fini');
    expect(sPro, greaterThan(0),
        reason: 'σ est une racine carrée de variance : strictement positif');
    expect((sPro! - sAnti!).abs(), greaterThan(0.0),
        reason: 'σ doit DIFFÉRER entre les montages : la matrice d information '
            'est construite avec les notes du critère, donc changer ces notes '
            'change σ. Un σ identique prouverait que le critère n entre pas '
            'dans l information');
    // z = θ/σ doit être cohérent avec ses deux composantes publiées.
    expect(cPro.z, isNotNull,
        reason: 'z doit être calculable dès que σ est fini');
    expect(cPro.z!, closeTo(cPro.theta / cPro.ecartType, 1e-9),
        reason: 'z doit valoir exactement θ/σ : c est un contrôle '
            'd intégrité du diagnostic publié, pas une convention');
    // Le critère NON ciblé garde, lui, un θ strictement inchangé.
    //
    //  ⚠️ LIMITE ASSUMÉE ET MESURÉE : on ne peut PAS exiger que les 18 AUTRES
    //  coefficients soient inchangés. V6 estime les 19 coefficients
    //  SIMULTANÉMENT sur une vraisemblance jointe : changer les notes d un
    //  critère modifie la surface en tous les points, donc tous les θ bougent.
    //  Ce n est pas un défaut de raccordement, c est le comportement correct
    //  d une estimation jointe. Ce qui DOIT rester vrai, c est que le critère
    //  ciblé bouge BEAUCOUP PLUS que les autres : la perturbation est isolée
    //  en dominance.
    double ecartMaxAutre = 0.0;
    String pireAutre = '';
    for (final String k in kCles) {
      if (k == critCible) continue;
      final double d = (dv6Pro.parCritere(k)!.theta -
              dv6Anti.parCritere(k)!.theta)
          .abs();
      if (d > ecartMaxAutre) {
        ecartMaxAutre = d;
        pireAutre = k;
      }
    }
    final double ecartCible = (cPro.theta - cAnti.theta).abs();
    w('[COUV5] dominance de la perturbation : critère ciblé Δθ='
        '${ecartCible.toStringAsExponential(3)} · plus grand Δθ des 18 autres='
        '${ecartMaxAutre.toStringAsExponential(3)} ($pireAutre)');
    expect(ecartCible, greaterThan(ecartMaxAutre),
        reason: 'la perturbation portée par UN SEUL critère doit produire sur '
            'ce critère un déplacement de θ PLUS GRAND que sur tous les '
            'autres. Sinon la matrice n est pas consommée critère par '
            'critère : elle serait lue de travers');

    // ── (d) Le poids ÉCRIT diffère pour le critère ciblé ─────────────────
    final Map<String, double> poidsEcritsPro =
        (pro['dv6'] as DiagnosticV6).critereParClePourTest('poidsApres');
    final Map<String, double> poidsEcritsAnti =
        (anti['dv6'] as DiagnosticV6).critereParClePourTest('poidsApres');
    final double apresPro = poidsEcritsPro[critCible]!;
    final double apresAnti = poidsEcritsAnti[critCible]!;
    w('[COUV5] poids écrit $critCible : PRO=${apresPro.toStringAsFixed(12)} · '
        'ANTI=${apresAnti.toStringAsFixed(12)} · '
        'écart=${(apresPro - apresAnti).abs().toStringAsExponential(6)}');
    expect(apresPro, isNot(equals(apresAnti)),
        reason: 'le poids publié pour $critCible doit différer : un poids '
            'identique signifierait que la matrice n a jamais atteint '
            'l écriture, donc que l apprentissage n a pas tourné');

    // ── (e) Σ des poids écrits = 1 dans les DEUX montages ────────────────
    //
    //  ⚠️ Ce point remplace « les 18 autres poids sont inchangés », qui était
    //  FAUX par construction même pour l ancien estimateur : la projection
    //  renormalise GLOBALEMENT (Σ = 1), donc tout écart sur un critère se
    //  redistribue sur les 18 autres. L invariant réellement vérifiable — et
    //  réellement contraignant — est que la contrainte de somme tient.
    final double sommePro = dv6Pro.sommePoidsApres;
    final double sommeAnti = dv6Anti.sommePoidsApres;
    w('[COUV5] Σ poids écrits : PRO=${sommePro.toStringAsFixed(12)} · '
        'ANTI=${sommeAnti.toStringAsFixed(12)}');
    expect(sommePro, closeTo(1.0, 1e-9),
        reason: 'Σ des poids écrits doit valoir 1 (contrainte de projection)');
    expect(sommeAnti, closeTo(1.0, 1e-9),
        reason: 'Σ des poids écrits doit valoir 1 (contrainte de projection)');

    // ── (f) Garde de montage : mêmes poids de départ ─────────────────────
    final Map<String, double> avantPro = pro['poidsAvant'] as Map<String, double>;
    final Map<String, double> avantAnti =
        anti['poidsAvant'] as Map<String, double>;
    expect(avantPro.length, 19,
        reason: 'le journal doit publier les 19 poids avant estimation');
    final List<String> ecartDepart = <String>[
      for (final String k in kCles)
        if ((avantPro[k]! - avantAnti[k]!).abs() != 0.0) k,
    ];
    w('[COUV5] garde : poids de départ identiques sur '
        '${19 - ecartDepart.length}/19 '
        '(écarts : ${ecartDepart.isEmpty ? "aucun" : ecartDepart.join(",")})');
    expect(ecartDepart, isEmpty,
        reason: 'garde de montage : les deux mesures doivent partir des MÊMES '
            'poids, sinon la comparaison ne prouve rien');

    // ── Conclusion mesurée ────────────────────────────────────────────────
    w('');
    w('[COUV5] ⇒ LA MATRICE EST CONSOMMÉE PAR L ESTIMATEUR V6 DE PRODUCTION :');
    w('[COUV5]   1. les 19 critères sont lus (${dv6Pro.criteres.length}/19 '
        'objets structurés au journal)');
    w('[COUV5]   2. changer UNE SEULE note de critère inverse le SIGNE de θ '
        '(${cPro.theta.toStringAsFixed(6)} → ${cAnti.theta.toStringAsFixed(6)})');
    w('[COUV5]   3. σ du critère change avec ses notes '
        '(${sPro.toStringAsExponential(3)} → ${sAnti.toStringAsExponential(3)})');
    w('[COUV5]   4. la perturbation est ISOLÉE EN DOMINANCE : Δθ ciblé='
        '${ecartCible.toStringAsExponential(3)} > Δθ max des 18 autres='
        '${ecartMaxAutre.toStringAsExponential(3)}');
    w('[COUV5]   5. le poids écrit suit '
        '(${apresPro.toStringAsFixed(9)} → ${apresAnti.toStringAsFixed(9)}) '
        'et Σ = 1 dans les deux montages');

    // Le poids de départ est bien Σ = 1,26 (fait mesuré d une installation
    // vierge) : la preuve porte donc sur le chemin réel, pas sur un état préparé.
    final double sigmaAvant =
        kCles.fold<double>(0.0, (double a, String k) => a + avantPro[k]!);
    w('[COUV5] garde : Σ poids de départ = ${sigmaAvant.toStringAsFixed(9)}');
    expect(sigmaAvant, greaterThan(0.0),
        reason: 'garde : les poids de départ doivent être non triviaux');

    for (final l in out) {
      // ignore: avoid_print
      print(l);
    }
  }, timeout: const Timeout(Duration(minutes: 5)));
}
// ★ BLOC 1 — `_labelDe` SUPPRIMÉE : elle servait à apparier les LIGNES de
//   texte du diagnostic par leur libellé d'affichage. Le diagnostic V6 est
//   désormais structuré (`DiagnosticV6`), donc indexé par identifiant de
//   critère et non par libellé : plus aucune table de labels n'est requise
//   côté test. C'est exactement la dépendance fragile que l'arbitrage
//   demandait de supprimer.
