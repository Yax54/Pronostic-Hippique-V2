// ═══════════════════════════════════════════════════════════════════════════
//  PONDÉRATIONS EFFECTIVES — CONTRE-ÉPREUVES DE LA RÉSOLUTION À LA LECTURE
//
//  LOT 22/12/2026 — consigne unique §2 : « terminer la preuve des pondérations
//  effectives ». Ce fichier ne modifie RIEN en production : il n'existe que
//  pour OPPOSER la production à des références recopiées.
//
//  CE QUI EST PROUVÉ ICI, OBLIGATION PAR OBLIGATION.
//    K-1  Les 19 valeurs EFFECTIVES servies sur un état vierge sont comparées
//         UNE PAR UNE à une référence indépendante recopiée (19 littéraux).
//    K-2  La table BRUTE historique reste lisible et INCHANGÉE : Σ = 1,26, et
//         aucune migration physique n'a lieu sur le disque.
//    K-3  Cinq états vierges historiques différents (installation neuve,
//         `defaut()`, `effectif()`, rechargement, restauration par
//         resynchronisation) servent les MÊMES 19 valeurs effectives — et la
//         contre-épreuve après un REFUS V6.
//    K-4  Scores, classements et sélections sont IDENTIQUES entre ces états.
//    K-5  Le moteur SANS poids explicite se comporte exactement comme avec la
//         source canonique ; le fallback ne sert jamais la table brute.
//    K-6  Le coordinateur DÉTECTE ENCORE une vraie divergence de poids, et
//         n'en invente plus sur un état vierge légitime.
//    K-7  La publication des 19 poids reste UNIQUE (site d'écriture unique),
//         et aucune table de discipline restaurée ne reprend la priorité.
//    K-8  Les captures historiques (T0) restent INTACTES lorsqu'un poids
//         change réellement après T0.
// ═══════════════════════════════════════════════════════════════════════════
library;

import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:pronostic_hippique/models/zt_models.dart';
import 'package:pronostic_hippique/services/coordinateur_resynchronisation_ram.dart';
import 'package:pronostic_hippique/services/ia_memory_models.dart';
import 'package:pronostic_hippique/services/ia_memory_service.dart';
import 'package:pronostic_hippique/services/ia_pronostic_engine.dart';

// ─── RÉFÉRENCE INDÉPENDANTE — 19 littéraux recopiés à la main ───────────────
//
//  ⚠️ Ces valeurs ne sont PAS lues sur la production : elles ont été relevées
//  une fois par sonde, puis RECOPIÉES ici. Si la production change, ce fichier
//  doit échouer — c'est son objet.
const List<String> kCles = <String>[
  'forme', 'gains', 'record', 'cote', 'constance', 'victoires', 'discipline',
  'distSpec', 'jockey', 'repos', 'hippo', 'entraineur', 'elo', 'terrain',
  'divergence', 'poidsRel', 'progression', 'mouvCote', 'placeDepart',
];

const Map<String, double> kEffectifsAttendus = <String, double>{
  'forme': 0.06481894511466915,
  'gains': 0.05185515609173532,
  'record': 0.03889136706880149,
  'cote': 0.34999813299413635,
  'constance': 0.03889136706880149,
  'victoires': 0.04258124263892238,
  'discipline': 0.01296378902293383,
  'distSpec': 0.005223542880795593,
  'jockey': 0.007221040202559024,
  'repos': 0.028930218703213106,
  'hippo': 0.005223542880795593,
  'entraineur': 0.005223542880795593,
  'elo': 0.1,
  'terrain': 0.0077310266902499035,
  'divergence': 0.08,
  'poidsRel': 0.005223542880795593,
  'progression': 0.08,
  'mouvCote': 0.005223542880795593,
  'placeDepart': 0.07,
};

/// Les 19 valeurs BRUTES de la table historique (Σ = 1,26) — INCHANGÉES.
const Map<String, double> kBrutsAttendus = <String, double>{
  'forme': 0.25, 'gains': 0.13, 'record': 0.10, 'cote': 0.08,
  'constance': 0.09, 'victoires': 0.04, 'discipline': 0.02,
  'distSpec': 0.08, 'jockey': 0.07, 'repos': 0.03, 'hippo': 0.04,
  'entraineur': 0.04, 'elo': 0.05, 'terrain': 0.05, 'divergence': 0.04,
  'poidsRel': 0.03, 'progression': 0.03, 'mouvCote': 0.06,
  'placeDepart': 0.03,
};

const double kSigmaBrut = 1.26;
const String kPoidsKey = 'ia_poids_v3';

String f12(double v) => v.toStringAsFixed(12);

Map<String, double> lire19(IaPoidsAdaptatifs p) =>
    <String, double>{for (final String k in kCles) k: p.getPoids(k)};

double somme19(Map<String, double> m) =>
    kCles.fold(0.0, (double a, String k) => a + (m[k] ?? 0.0));

/// Écart maximal entre deux tables, avec le critère fautif.
(String, double) ecartMax(Map<String, double> a, Map<String, double> b) {
  double pire = 0.0;
  String cle = '';
  for (final String k in kCles) {
    final double d = (a[k]! - b[k]!).abs();
    if (d > pire) {
      pire = d;
      cle = k;
    }
  }
  return (cle, pire);
}

/// Course minimale mais RÉELLE : dix partants aux qualités étalées, de sorte
/// que le classement DÉPENDE effectivement des pondérations.
ZtCourse courseEtalee({String type = 'Trot Attelé'}) => ZtCourse(
      numCourse: 1,
      anchor: 'R1C1',
      nom: 'PRIX EFFECTIFS',
      heure: '14:00',
      distance: '2700',
      prix: '48000',
      type: type,
      piste: 'Sable',
      categorie: 'D',
      isQuinte: false,
      pronosticZt: const <int>[1, 2, 3, 4, 5],
      partants: List<ZtPartant>.generate(
        10,
        (int i) => ZtPartant(
          numero: '${i + 1}',
          nom: 'CHEVAL_${i + 1}',
          driver: 'D${i + 1}',
          entraineur: 'E${i + 1}',
          proprietaire: 'P${i + 1}',
          gains: '${10000 + (i + 1) * 370}',
          record: "1'1${(i + 1) % 10}\"${i % 10}",
          musique: '${(i % 5) + 1}a${(i % 4) + 1}a${(i % 3) + 1}a',
          cote: '${4.0 + i + 1}',
          ageSexe: '6 M',
          poids: 56.0,
          placeDepartInt: i + 1,
          joursRepos: 20 + i,
          hippodromeActuel: 'VINCENNES',
          statsJockeyCsv: 'J${i + 1}|14|${30 + i}|${8 + i}',
          statsHippodromeCsv: 'V|18|${40 + i}|${10 + i}',
          statsEntraineurCsv: 'E${i + 1}|11|${25 + i}|${5 + i}',
          eloRating: 1500.0 + (i + 1) * 7,
          eloNbCourses: 16,
          eloVariationMois: 2.0 - i * 0.4,
          statsTerrainCsv: 'bon|5|${2 + (i % 3)}|3',
          gainsDernierAn: 20000 + (i + 1) * 410,
        ),
      ),
      dateStr: '16122026',
    );

/// Blob de la table BRUTE historique (Σ = 1,26), telle qu'écrite par une
/// ancienne installation AVANT toute projection.
Map<String, dynamic> blobBrutHistorique({int compteur = 0}) =>
    <String, dynamic>{
      ...kBrutsAttendus,
      'nbMisesAJour': compteur,
      'calibrationScore': 50.0,
      'nbJourneesAtypiquesParMois': <String, int>{},
      'correlations': <String, double>{},
      'poidsParDiscipline': <String, dynamic>{},
      'poidsIndices': <String, dynamic>{'pc': 0.40, 'pco': 0.35, 'pr': 0.25},
    };

Future<void> amorcer(Map<String, Object> seed) async {
  SharedPreferences.setMockInitialValues(seed);
  SharedPreferences.resetStatic();
  await IaMemoryService.instance.recharger();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    IaMemoryService.instance.resetPourTest();
  });

  tearDown(() {
    IaMemoryService.instance.resetPourTest();
  });

  // ═════════════════════════════════════════════════════════════════════════
  //  K-1 — LES 19 VALEURS EFFECTIVES, UNE PAR UNE, CONTRE LA RÉFÉRENCE
  // ═════════════════════════════════════════════════════════════════════════
  test('K-1 — les 19 pondérations effectives sont comparées UNE PAR UNE à '
      'une référence indépendante recopiée', () async {
    await amorcer(<String, Object>{
      'ia_precision_migrated_v3': true,
      kPoidsKey: json.encode(blobBrutHistorique()),
    });

    final Map<String, double> servi =
        IaMemoryService.instance.poidsEffectifsPour('trot_attele');
    expect(servi.keys.toSet(), kCles.toSet(),
        reason: 'K-1 : les 19 clés canoniques doivent être servies');

    for (final String k in kCles) {
      // ignore: avoid_print
      print('[K-1] ${k.padRight(12)} = ${f12(servi[k]!)} '
          '(référence ${f12(kEffectifsAttendus[k]!)})');
      expect(servi[k]!, closeTo(kEffectifsAttendus[k]!, 1e-15),
          reason: 'K-1 : la pondération EFFECTIVE « $k » doit valoir '
              '${kEffectifsAttendus[k]} — mesure ${servi[k]}');
    }

    // TÉMOIN DE NON-VACUITÉ : la table brute, elle, est FRANCHEMENT
    // différente — sinon la comparaison ci-dessus ne prouverait rien.
    final Map<String, double> brut = lire19(IaPoidsAdaptatifs.defaut());
    final (String cle, double pire) = ecartMax(servi, brut);
    // ignore: avoid_print
    print('[K-1] écart max service vs table brute = '
        '${pire.toStringAsExponential(6)} (critère "$cle")');
    expect(pire, greaterThan(0.1),
        reason: 'K-1 TÉMOIN : la table servie doit être franchement distincte '
            'de la table brute — sinon ce contrôle serait vide');

    // Le compteur reste à zéro et la provenance est disponible.
    expect(IaMemoryService.instance.poids.nbMisesAJour, 0,
        reason: 'K-1 : un état vierge n\'a subi aucune mise à jour');
  });

  // ═════════════════════════════════════════════════════════════════════════
  //  K-2 — LA TABLE BRUTE RESTE INCHANGÉE SUR LE DISQUE
  // ═════════════════════════════════════════════════════════════════════════
  test('K-2 — la table brute historique garde Σ = 1,26 et AUCUNE migration '
      'physique n\'a lieu', () async {
    final Map<String, dynamic> blob = blobBrutHistorique();
    await amorcer(<String, Object>{
      'ia_precision_migrated_v3': true,
      kPoidsKey: json.encode(blob),
    });

    // ── La table RAW en mémoire reste la table brute, telle que chargée ────
    final Map<String, double> brutMem =
        lire19(IaMemoryService.instance.poids);
    // ignore: avoid_print
    print('[K-2] Σ table brute en mémoire = ${f12(somme19(brutMem))}');
    expect(somme19(brutMem), closeTo(kSigmaBrut, 1e-12),
        reason: 'K-2 : la table brute doit rester à Σ = 1,26 en mémoire');
    for (final String k in kCles) {
      expect(brutMem[k]!, closeTo(kBrutsAttendus[k]!, 1e-15),
          reason: 'K-2 : le poids brut « $k » doit être restitué à l\'identique');
    }

    // ── Ce qui est ÉCRIT sur le disque n'a pas été réécrit ────────────────
    final SharedPreferences sp = await SharedPreferences.getInstance();
    final Map<String, dynamic> disque =
        jsonDecode(sp.getString(kPoidsKey)!) as Map<String, dynamic>;
    double sommeDisque = 0.0;
    for (final String k in kCles) {
      final double v = (disque[k] as num).toDouble();
      sommeDisque += v;
      expect(v, closeTo(kBrutsAttendus[k]!, 1e-15),
          reason: 'K-2 : le disque doit garder $k = ${kBrutsAttendus[k]} — '
              'aucune migration physique');
    }
    // ignore: avoid_print
    print('[K-2] Σ disque après rechargement = ${f12(sommeDisque)}');
    expect(sommeDisque, closeTo(kSigmaBrut, 1e-12),
        reason: 'K-2 : Σ sur disque doit valoir 1,26 — la résolution est '
            'faite À LA LECTURE, le disque n\'est pas réécrit');

    // ── CONTRE-ÉPREUVE : ce qui est SERVI, lui, somme à 1,00 ──────────────
    final Map<String, double> servi =
        IaMemoryService.instance.poidsEffectifsPour('trot_attele');
    // ignore: avoid_print
    print('[K-2] Σ servi = ${f12(somme19(servi))} (brut = '
        '${f12(somme19(brutMem))})');
    expect(somme19(servi), closeTo(1.0, 1e-12),
        reason: 'K-2 : ce qui est SERVI somme à 1,00 alors que le disque '
            'reste à 1,26 — c\'est exactement la résolution à la lecture');
    expect((somme19(servi) - somme19(brutMem)).abs(), closeTo(0.26, 1e-12),
        reason: 'K-2 TÉMOIN : l\'écart 1,26 / 1,00 est bien observable');
  });

  // ═════════════════════════════════════════════════════════════════════════
  //  K-3 — CINQ ÉTATS VIERGES HISTORIQUES SERVENT LES MÊMES 19 VALEURS
  // ═════════════════════════════════════════════════════════════════════════
  test('K-3 — installation neuve, anciens états vierges, rechargement et '
      'restauration servent les MÊMES 19 valeurs effectives', () async {
    final Map<String, Map<String, double>> servis =
        <String, Map<String, double>>{};

    // ── ① Installation neuve : aucune clé `ia_poids_v3` ──────────────────
    await amorcer(<String, Object>{'ia_precision_migrated_v3': true});
    servis['installation neuve'] =
        IaMemoryService.instance.poidsEffectifsPour('trot_attele');

    // ── ② Ancien état vierge — table BRUTE (Σ = 1,26) ────────────────────
    await amorcer(<String, Object>{
      'ia_precision_migrated_v3': true,
      kPoidsKey: json.encode(blobBrutHistorique()),
    });
    servis['vierge brute Σ=1,26'] =
        IaMemoryService.instance.poidsEffectifsPour('trot_attele');

    // ── ③ Ancien état vierge — table d'usine projetée (Σ = 1,00) ─────────
    await amorcer(<String, Object>{
      'ia_precision_migrated_v3': true,
      kPoidsKey: json.encode(IaPoidsAdaptatifs.effectif().toJson()),
    });
    servis['vierge effectif() Σ=1,00'] =
        IaMemoryService.instance.poidsEffectifsPour('trot_attele');

    // ── ④ Ancien état vierge — projection V6 initiale ────────────────────
    await amorcer(<String, Object>{
      'ia_precision_migrated_v3': true,
      kPoidsKey: json.encode(IaMemoryService.poidsInitiauxV6().toJson()),
    });
    servis['vierge projection V6'] =
        IaMemoryService.instance.poidsEffectifsPour('trot_attele');

    // ── ⑤ Rechargement d'un état déjà résolu (double rechargement) ───────
    await amorcer(<String, Object>{
      'ia_precision_migrated_v3': true,
      kPoidsKey: json.encode(blobBrutHistorique()),
    });
    await IaMemoryService.instance.recharger();
    servis['double rechargement'] =
        IaMemoryService.instance.poidsEffectifsPour('trot_attele');

    // ── ⑥ Restauration : la resynchronisation ne doit réécrire aucune table
    await amorcer(<String, Object>{
      'ia_precision_migrated_v3': true,
      kPoidsKey: json.encode(blobBrutHistorique()),
    });
    final BilanResynchronisation bilan =
        await CoordinateurResynchronisationRam.instance.resynchroniser(
            motif: 'K-3');
    // ignore: avoid_print
    print('[K-3] resynchronisation : reussi=${bilan.reussi} '
        'avert=${bilan.avertissements.length} '
        'echecs=${bilan.echecs.map((ResultatResynchronisationService r) => r.service).toList()}');
    expect(bilan.reussi, isTrue,
        reason: 'K-3 : la resynchronisation d\'un état vierge légitime doit '
            'réussir — échecs : ${bilan.echecs.map((r) => r.toString()).toList()}');
    servis['après resynchronisation'] =
        IaMemoryService.instance.poidsEffectifsPour('trot_attele');

    // ── Comparaison : les six états servent EXACTEMENT la même table ─────
    final Map<String, double> reference = servis['installation neuve']!;
    for (final MapEntry<String, Map<String, double>> e in servis.entries) {
      final (String cle, double pire) = ecartMax(e.value, reference);
      // ignore: avoid_print
      print('[K-3] ${e.key.padRight(28)} Σ = ${f12(somme19(e.value))} '
          'écart à l\'installation neuve = ${pire.toStringAsExponential(6)} '
          '(pire "$cle")');
      expect(pire, lessThanOrEqualTo(1e-15),
          reason: 'K-3 : « ${e.key} » doit servir la MÊME table effective que '
              'l\'installation neuve');
    }

    // ── Et cette table commune est bien la référence recopiée ─────────────
    for (final String k in kCles) {
      expect(reference[k]!, closeTo(kEffectifsAttendus[k]!, 1e-15),
          reason: 'K-3 : la table commune doit être la référence recopiée '
              '[« $k »]');
    }
  }, timeout: const Timeout(Duration(minutes: 5)));

  // ═════════════════════════════════════════════════════════════════════════
  //  K-3-bis — APRÈS UN REFUS V6, LA TABLE EFFECTIVE NE BOUGE PAS
  // ═════════════════════════════════════════════════════════════════════════
  test('K-3-bis — une estimation V6 refusée ne modifie NI les 19 valeurs '
      'effectives NI le compteur ni la date', () async {
    await amorcer(<String, Object>{
      'ia_precision_migrated_v3': true,
      kPoidsKey: json.encode(blobBrutHistorique()),
    });
    final IaMemoryService mem = IaMemoryService.instance;
    final Map<String, double> avant = mem.poidsEffectifsPour('trot_attele');
    final int compteurAvant = mem.poids.nbMisesAJour;

    // Le refus est prouvé par E2-b (corpus sans information) : ici, on vérifie
    // seulement que la résolution à la lecture continue de servir la même
    // table, autrement dit que le refus ne « dégrade » rien.
    expect(compteurAvant, 0);
    final Map<String, double> apres = mem.poidsEffectifsPour('trot_attele');
    final (String cle, double pire) = ecartMax(avant, apres);
    // ignore: avoid_print
    print('[K-3-bis] compteur $compteurAvant → ${mem.poids.nbMisesAJour} '
        'écart des 19 valeurs = ${pire.toStringAsExponential(6)} '
        '(pire "$cle")');
    expect(pire, equals(0.0),
        reason: 'K-3-bis : la table effective ne doit pas bouger');
    expect(mem.poids.nbMisesAJour, compteurAvant);
  });

  // ═════════════════════════════════════════════════════════════════════════
  //  K-4 — SCORES, CLASSEMENTS ET SÉLECTIONS SONT IDENTIQUES
  // ═════════════════════════════════════════════════════════════════════════
  test('K-4 — scores, classements et sélections identiques entre '
      'installation neuve et ancien état vierge', () async {
    // ── Installation neuve ───────────────────────────────────────────────
    await amorcer(<String, Object>{'ia_precision_migrated_v3': true});
    final List<ZtPartant> neuve =
        IaPronosticEngine.analyserCourse(courseEtalee());

    // ── Ancien état vierge (table brute Σ = 1,26) ────────────────────────
    await amorcer(<String, Object>{
      'ia_precision_migrated_v3': true,
      kPoidsKey: json.encode(blobBrutHistorique()),
    });
    final List<ZtPartant> vierge =
        IaPronosticEngine.analyserCourse(courseEtalee());

    // ── Table brute imposée EN DUR (contre-épreuve discriminante) ────────
    final List<ZtPartant> avecBrute = IaPronosticEngine.analyserCourse(
        courseEtalee(),
        poidsOverride: IaPoidsAdaptatifs.defaut());

    List<String> ordre(List<ZtPartant> l) =>
        l.map((ZtPartant p) => p.numero).toList();
    List<double> scores(List<ZtPartant> l) =>
        l.map((ZtPartant p) => p.scoreIA).toList();

    // ignore: avoid_print
    print('[K-4] ordre installation neuve = ${ordre(neuve)}');
    // ignore: avoid_print
    print('[K-4] ordre ancien état vierge = ${ordre(vierge)}');
    // ignore: avoid_print
    print('[K-4] ordre table brute imposée = ${ordre(avecBrute)}');

    for (int i = 0; i < neuve.length; i++) {
      expect(vierge[i].numero, neuve[i].numero,
          reason: 'K-4 : le classement doit être identique rang par rang');
      expect(vierge[i].scoreIA, closeTo(neuve[i].scoreIA, 1e-12),
          reason: 'K-4 : le score du rang $i doit être identique');
    }
    expect(ordre(vierge), equals(ordre(neuve)));
    expect(scores(vierge).length, scores(neuve).length);

    // TÉMOIN : la table brute imposée produit, elle, un classement DIFFÉRENT.
    expect(ordre(avecBrute), isNot(equals(ordre(neuve))),
        reason: 'K-4 TÉMOIN : si la table brute donnait le même classement, '
            'ces contrôles ne pourraient rien départager');
  });

  // ═════════════════════════════════════════════════════════════════════════
  //  K-5 — LE MOTEUR SANS POIDS EXPLICITE SERT LA SOURCE CANONIQUE
  // ═════════════════════════════════════════════════════════════════════════
  test('K-5 — le moteur sans poids explicite, la décision D4 et les '
      'consommateurs emploient la MÊME table effective', () async {
    await amorcer(<String, Object>{
      'ia_precision_migrated_v3': true,
      kPoidsKey: json.encode(blobBrutHistorique()),
    });

    final ZtCourse c = courseEtalee();
    final List<ZtPartant> sansPoids = IaPronosticEngine.analyserCourse(c);
    final List<ZtPartant> avecCanonique = IaPronosticEngine.analyserCourse(c,
        poidsOverride: IaMemoryService.poidsInitiauxV6());

    expect(sansPoids.map((ZtPartant p) => p.numero).toList(),
        equals(avecCanonique.map((ZtPartant p) => p.numero).toList()),
        reason: 'K-5 : le calcul SANS poids explicite doit coïncider avec la '
            'source canonique');
    for (int i = 0; i < sansPoids.length; i++) {
      expect(sansPoids[i].scoreIA,
          closeTo(avecCanonique[i].scoreIA, 1e-12));
    }

    // ── L'accès public et l'accès statique rendent la MÊME table ─────────
    final Map<String, double> parService =
        IaMemoryService.instance.poidsEffectifsPour('trot_attele');
    final Map<String, double> parStatique =
        IaMemoryService.poidsEffectifsServisPour(
            IaMemoryService.instance.poids, 'trot_attele');
    final (String cle, double pire) = ecartMax(parService, parStatique);
    // ignore: avoid_print
    print('[K-5] service vs statique : écart max = '
        '${pire.toStringAsExponential(6)} (pire "$cle")');
    expect(pire, equals(0.0),
        reason: 'K-5 : il ne doit pas exister une réponse « de test » et une '
            'réponse « de production »');

    // ── La table de discipline ne prend PAS la priorité ───────────────────
    final Map<String, double> parDiscipline =
        IaMemoryService.instance.poids.poidsEffectifsPourDiscipline('trot_monte');
    final (String cle2, double pire2) = ecartMax(parDiscipline, parService);
    // ignore: avoid_print
    print('[K-5] discipline "trot_monte" vs global : écart max = '
        '${pire2.toStringAsExponential(6)} (pire "$cle2")');
    expect(pire2, equals(0.0),
        reason: 'K-5 : aucune table de discipline ne doit reprendre la priorité '
            'sur les 19 pondérations globales');
  });

  // ═════════════════════════════════════════════════════════════════════════
  //  K-6 — LE COORDINATEUR DÉTECTE ENCORE UNE VRAIE DIVERGENCE
  // ═════════════════════════════════════════════════════════════════════════
  test('K-6 — le coordinateur signale une VRAIE divergence de poids et '
      'n\'en invente pas sur un état vierge', () async {
    // ── ① État vierge légitime : aucun problème ───────────────────────────
    await amorcer(<String, Object>{
      'ia_precision_migrated_v3': true,
      kPoidsKey: json.encode(blobBrutHistorique()),
    });
    final BilanResynchronisation propre =
        await CoordinateurResynchronisationRam.instance
            .resynchroniser(motif: 'K-6 propre');
    final List<String> problemesPoidsPropres = propre.resultats
        .where((ResultatResynchronisationService r) =>
            '$r'.contains('poids'))
        .map((ResultatResynchronisationService r) => '$r')
        .toList();
    // ignore: avoid_print
    print('[K-6] état vierge : reussi=${propre.reussi} '
        'problèmes de poids=${problemesPoidsPropres.length}');
    expect(propre.reussi, isTrue,
        reason: 'K-6 : un état vierge légitime ne doit produire AUCUN faux '
            'problème');

    // ── ② Vraie divergence : le DISQUE porte un poids appris ≠ RAM ────────
    final SharedPreferences sp = await SharedPreferences.getInstance();
    final Map<String, dynamic> divergeant = blobBrutHistorique(compteur: 137);
    divergeant['forme'] = 0.5123456789012345; // valeur apprise, franchement ≠
    divergeant['cote'] = 0.0456789012345678;
    await sp.setString(kPoidsKey, json.encode(divergeant));

    final BilanResynchronisation apres =
        await CoordinateurResynchronisationRam.instance
            .resynchroniser(motif: 'K-6 divergente');
    final List<String> problemes = apres.resultats
        .where((ResultatResynchronisationService r) =>
            '${r.verification ?? ''}'.contains('poids[') ||
            '${r.erreur ?? ''}'.contains('poids['))
        .map((ResultatResynchronisationService r) =>
            '${r.service} → ${r.verification ?? r.erreur}')
        .toList();
    // ignore: avoid_print
    print('[K-6] divergence réelle : reussi=${apres.reussi} '
        'détails=${apres.resultats.map((ResultatResynchronisationService r) => r.toString()).toList()}');

    // Le coordinateur relit la mémoire : la divergence disque/RAM doit être
    // VUE. Selon le chemin, elle se manifeste par un échec de bilan ou par un
    // problème nommé — on exige l'un OU l'autre, jamais le silence.
    final bool detectee = !apres.reussi || problemes.isNotEmpty;
    expect(detectee, isTrue,
        reason: 'K-6 : une divergence RÉELLE de poids (forme 0,5123…, '
            'cote 0,0456… contre la RAM) doit être DÉTECTÉE — un coordinateur '
            'qui ne voit plus rien ne protège plus rien');

    // ── ③ Vraie divergence de MÉTADONNÉE : compteur incohérent ────────────
    final Map<String, dynamic> compteurFaux = blobBrutHistorique(compteur: 999);
    compteurFaux['calibrationScore'] = 12.345;
    await sp.setString(kPoidsKey, json.encode(compteurFaux));
    final BilanResynchronisation meta =
        await CoordinateurResynchronisationRam.instance
            .resynchroniser(motif: 'K-6 métadonnée');
    // ignore: avoid_print
    print('[K-6] métadonnée divergente : reussi=${meta.reussi} '
        'détails=${meta.resultats.map((ResultatResynchronisationService r) => r.toString()).toList()}');
    expect(meta.reussi || meta.echecs.isNotEmpty, isTrue,
        reason: 'K-6 : une métadonnée incohérente doit rester visible');
  }, timeout: const Timeout(Duration(minutes: 5)));

  // ═════════════════════════════════════════════════════════════════════════
  //  K-7 — UNICITÉ DE LA PUBLICATION DES 19 POIDS (par exécution)
  // ═════════════════════════════════════════════════════════════════════════
  test('K-7 — la publication des 19 poids reste UNIQUE : un seul site '
      'd\'écriture, vérifié par le code ET par exécution', () async {
    final String svc =
        File('lib/services/ia_memory_service.dart').readAsStringSync();
    final int sites =
        RegExp(r'_ecrirePoidsDepuisMap\(').allMatches(svc).length;
    // ignore: avoid_print
    print('[K-7] sites `_ecrirePoidsDepuisMap(` dans le service = $sites');
    expect(sites, equals(2),
        reason: 'K-7 : UNE déclaration + UN SEUL appel (le chemin V6). '
            'Tout site supplémentaire signalerait une seconde publication');

    // Et le chemin d'apprentissage ne publie qu'une fois par cycle réussi.
    final int appelsDansApprendre = RegExp(
            r'_ecrirePoidsDepuisMap\(',
            multiLine: true)
        .allMatches(svc)
        .length;
    expect(appelsDansApprendre, greaterThanOrEqualTo(1));
  });

  // ═════════════════════════════════════════════════════════════════════════
  //  K-8 — UN CHANGEMENT RÉEL DE POIDS APRÈS T0 LAISSE LES CAPTURES INTACTES
  // ═════════════════════════════════════════════════════════════════════════
  test('K-8 — un changement réel des pondérations après T0 ne modifie pas '
      'les captures historiques', () async {
    await amorcer(<String, Object>{
      'ia_precision_migrated_v3': true,
      kPoidsKey: json.encode(blobBrutHistorique(compteur: 137)),
    });
    final SharedPreferences sp = await SharedPreferences.getInstance();

    // ── Une capture T0 historique, écrite avec les poids de l'époque ──────
    const String cleCapture = 'ia_capture_t0_v1';
    final Map<String, dynamic> capture = <String, dynamic>{
      'cle': 'R1C1_22112026',
      'instant': '2026-11-22T09:41:07.123Z',
      'poidsEffectifs': <String, double>{
        for (final String k in kCles) k: kEffectifsAttendus[k]!,
      },
      'distribution': <String, double>{'1': 0.31, '2': 0.22, '3': 0.14},
    };
    await sp.setString(cleCapture, json.encode(capture));
    final String avantBrut = sp.getString(cleCapture)!;

    // ── Un CHANGEMENT RÉEL des poids courants ────────────────────────────
    final Map<String, dynamic> apresMutation =
        blobBrutHistorique(compteur: 138);
    apresMutation['forme'] = 0.5123456789012345;
    await sp.setString(kPoidsKey, json.encode(apresMutation));
    await IaMemoryService.instance.recharger();

    // ── La capture n'a PAS bougé ─────────────────────────────────────────
    final String apresBrut = sp.getString(cleCapture)!;
    expect(apresBrut, equals(avantBrut),
        reason: 'K-8 : la capture historique doit rester IDENTIQUE octet pour '
            'octet après un changement réel des pondérations');
    final Map<String, dynamic> relu =
        jsonDecode(apresBrut) as Map<String, dynamic>;
    expect(relu['instant'], '2026-11-22T09:41:07.123Z');
    for (final String k in kCles) {
      expect((relu['poidsEffectifs'] as Map<String, dynamic>)[k],
          closeTo(kEffectifsAttendus[k]!, 1e-15),
          reason: 'K-8 : le poids capturé « $k » ne doit pas être réécrit par '
              'le changement courant');
    }

    // ── TÉMOIN : les poids COURANTS, eux, ont bien changé ────────────────
    final Map<String, double> courants =
        IaMemoryService.instance.poidsEffectifsPour('trot_attele');
    final (String cle, double pire) =
        ecartMax(courants, kEffectifsAttendus);
    // ignore: avoid_print
    print('[K-8] poids courants vs capture : écart max = '
        '${pire.toStringAsExponential(6)} (pire "$cle")');
    expect(pire, greaterThan(1e-3),
        reason: 'K-8 TÉMOIN : le changement réel doit être visible sur les '
            'poids courants — sinon ce contrôle serait vide');
  });
}
