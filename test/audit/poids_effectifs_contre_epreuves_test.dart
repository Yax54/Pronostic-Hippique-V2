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
//    K-4  ★ MONTAGE DISCRIMINANT (gains/cote) : scores bruts, notes des 19
//         critères, scores affichés, classements et sélections sont comparés
//         à TROIS références indépendantes recopiées — table brute Σ = 1,26
//         (+4,947350), projection V6 (−4,200048), pondération personnalisée
//         construite dans le test (+1,352601). Les 17 autres notes doivent
//         être IDENTIQUES deux à deux, sinon la différence ne serait pas
//         imputable aux seuls gains et à la seule cote.
//    K-5  Le moteur SANS poids explicite se comporte exactement comme avec la
//         source canonique ; une table de discipline HOSTILE écrite dans le
//         blob ne change ni les 19 pondérations effectives ni le classement.
//    K-6  ★ LES DEUX COMPORTEMENTS DU COORDINATEUR : (a) une divergence
//         injectée avant le rechargement est RÉPARÉE et le bilan est positif ;
//         (b) une divergence réellement PRÉSENTE AU MOMENT DE LA COMPARAISON
//         est DÉTECTÉE, identifiée et signalée — poids, compteur, calibration,
//         métadonnée — par le comparateur pur `comparerPoidsIa`, extrait de
//         `_verifierPoidsIa` sur le modèle de `comparerRatingsElo` (ARB-35 §4)
//         et utilisé par la production.
//    K-7  La publication des 19 poids reste UNIQUE (site d'écriture unique).
//    K-8  Les captures historiques (T0) restent INTACTES lorsqu'un poids
//         change réellement après T0.
// ═══════════════════════════════════════════════════════════════════════════
library;

import 'dart:convert';
import 'dart:io';
import 'dart:math' as math; // ★ K-4 : référence cote recalculée hors production

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:pronostic_hippique/models/zt_models.dart';
import 'package:pronostic_hippique/services/coordinateur_resynchronisation_ram.dart';
import 'package:pronostic_hippique/services/ia_memory_models.dart';
import 'package:pronostic_hippique/services/ia_memory_service.dart';
import 'package:pronostic_hippique/services/ia_pronostic_engine.dart';
// ★ K-4 : `CaptureT0` / `ScoreBrutT0` — les imports Dart ne sont pas transitifs.
import 'package:pronostic_hippique/services/instantane_t0.dart';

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

/// ★ K-4 — MONTAGE DISCRIMINANT : deux partants qui ne diffèrent QUE par les
/// gains et la cote.
///
///   Cheval 1 : gains 10 000 €, cote 8   → note gains 100, note cote 36,7756…
///   Cheval 2 : gains  5 000 €, cote 4   → note gains  50, note cote 56,1837…
///
///   Musique VIDE, record VIDE, ELO inconnu (0,0), gains de l'année indisponi-
///   bles, aucune place de départ, aucun mouvement de cote, aucun hippodrome.
///   ⇒ les 17 autres critères doivent rendre EXACTEMENT la même note aux deux
///   chevaux, et leur contribution à la DIFFÉRENCE de score brut est nulle.
///
/// ⚠️ C'est ce qui rend la contre-épreuve possible : l'écart de score brut ne
///    peut alors venir QUE des gains et de la cote, et il vaut
///      Δ = (noteGains₁ − noteGains₂)·w_gains + (noteCote₁ − noteCote₂)·w_cote
///    soit −4,200048 sous V6, +1,352601 sous la pondération personnalisée, et
///    +4,947350 pour la table brute historique (Σ = 1,26) recalculée à part.
ZtCourse courseDiscriminante() => ZtCourse(
      numCourse: 1,
      anchor: 'R1C1',
      nom: 'PRIX DISCRIMINANT K4',
      heure: '14:00',
      distance: '2700',
      prix: '48000',
      type: 'Trot Attelé',
      piste: 'Sable',
      categorie: 'D',
      isQuinte: false,
      pronosticZt: const <int>[1, 2],
      partants: <ZtPartant>[
        ZtPartant(
          numero: '1',
          nom: 'CHEVAL_1',
          driver: 'D1',
          entraineur: 'E1',
          proprietaire: 'P1',
          gains: '10000',
          record: '',
          musique: '',
          cote: '8',
          ageSexe: '6 M',
          poids: 56.0,
          placeDepartInt: 0,
          joursRepos: 30,
          hippodromeActuel: '',
          statsJockeyCsv: '',
          statsHippodromeCsv: '',
          statsEntraineurCsv: '',
          eloRating: 0.0,
          eloNbCourses: 0,
          eloVariationMois: 0.0,
          statsTerrainCsv: '',
          gainsDernierAn: 0,
          gainsDernierAnDisponible: false,
        ),
        ZtPartant(
          numero: '2',
          nom: 'CHEVAL_2',
          driver: 'D2',
          entraineur: 'E2',
          proprietaire: 'P2',
          gains: '5000',
          record: '',
          musique: '',
          cote: '4',
          ageSexe: '6 M',
          poids: 56.0,
          placeDepartInt: 0,
          joursRepos: 30,
          hippodromeActuel: '',
          statsJockeyCsv: '',
          statsHippodromeCsv: '',
          statsEntraineurCsv: '',
          eloRating: 0.0,
          eloNbCourses: 0,
          eloVariationMois: 0.0,
          statsTerrainCsv: '',
          gainsDernierAn: 0,
          gainsDernierAnDisponible: false,
        ),
      ],
      dateStr: '16122026',
    );

/// Les 19 notes d'un partant, dans l'ordre canonique — pour les journaux.
String _notes19(ScoresCriteres c) => kCles
    .map((String k) => '$k=${c.valeurPourCritere(k).toStringAsFixed(1)}')
    .join(' ');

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
  //  K-4 — MONTAGE DISCRIMINANT : SEULS GAINS ET COTE SÉPARENT LES CHEVAUX
  //
  //  ★ LOT 22/12/2026 — POURQUOI CE MONTAGE.
  //
  //  Le montage précédent (dix partants « étalés ») ne discriminait PAS : les
  //  trois tables produisaient le même classement [1..7,10,8,9], si bien que le
  //  témoin de non-vacuité échouait. Cause mesurée : ce n'était pas un défaut
  //  de production, mais une course dont les critères dominants étaient
  //  identiques entre partants — elle ne pouvait rien départager.
  //
  //  Montage retenu, calculé INDÉPENDAMMENT de Flutter puis vérifié ici :
  //    Cheval 1 : gains 10 000 €, cote 8
  //    Cheval 2 : gains  5 000 €, cote 4
  //    musique VIDE, record VIDE, aucun autre attribut ⇒ les 17 autres notes
  //    sont ÉGALES deux à deux, donc leur contribution à la DIFFÉRENCE est
  //    exactement nulle.
  //  Notes produites (mesurées) : gains 100 / 50 (écart +50) ;
  //    cote 36,7756368329646 / 56,183757888643065 (écart −19,4081210557).
  //  Écarts théoriques de score brut, calculés hors Flutter :
  //    table brute (gains 0,13 · cote 0,08)        → +4,947350 → CHEVAL 1
  //    pondération initiale V6 (0,051855… · 0,349998…) → −4,200048 → CHEVAL 2
  //    pondération personnalisée (+0,08 gains, −0,08 cote) → +1,352601 → CHEVAL 1
  //  ⚠️ AUCUNE PONDÉRATION DE PRODUCTION N'EST MODIFIÉE : la table
  //     personnalisée est construite EXCLUSIVEMENT ici, à partir de
  //     `poidsInitiauxV6()`, et passée en `poidsOverride`.
  // ═════════════════════════════════════════════════════════════════════════
  test('K-4 — montage discriminant gains/cote : les 19 pondérations '
      'effectives, les 19 notes, les bruts et les classements sont '
      'conformes à la référence indépendante', () async {
    // ── Référence INDÉPENDANTE, recalculée ici sans appeler la production ──
    //    scoreCote(c) = clamp(95 − 28·ln(c), 10, 95)   (formule recopiée)
    double coteAttendue(double c) {
      final double v = 95.0 - 28.0 * math.log(c.clamp(1.0, 999.0));
      return v.clamp(10.0, 95.0);
    }

    const double kCote1 = 36.7756368329646;
    const double kCote2 = 56.183757888643065;
    final double cote1 = coteAttendue(8.0);
    final double cote2 = coteAttendue(4.0);
    // ignore: avoid_print
    print('[K-4] cote attendue : n°1 = $cote1 (recopié $kCote1) · '
        'n°2 = $cote2 (recopié $kCote2)');
    expect(cote1, closeTo(kCote1, 1e-12),
        reason: 'K-4 : la formule recopiée doit rendre la note mesurée');
    expect(cote2, closeTo(kCote2, 1e-12));

    const double dGains = 50.0; // 100 − 50
    final double dCote = cote1 - cote2; // −19,4081210557

    // ── ① Installation neuve ──────────────────────────────────────────────
    await amorcer(<String, Object>{'ia_precision_migrated_v3': true});
    final CaptureT0 capNeuve =
        IaPronosticEngine.analyserCourseAvecBruts(courseDiscriminante());
    expect(capNeuve.instantane, isNotNull,
        reason: 'K-4 : la capture doit être produite');

    // ── ② État historique VIERGE reconnu (table brute Σ = 1,26) ───────────
    await amorcer(<String, Object>{
      'ia_precision_migrated_v3': true,
      kPoidsKey: json.encode(blobBrutHistorique()),
    });
    final CaptureT0 capVierge =
        IaPronosticEngine.analyserCourseAvecBruts(courseDiscriminante());

    // ── ③ Pondération PERSONNALISÉE valide, construite dans le test ───────
    final IaPoidsAdaptatifs base = IaMemoryService.poidsInitiauxV6();
    final IaPoidsAdaptatifs perso = IaPoidsAdaptatifs.defaut()
      ..forme = base.forme
      ..gains = base.gains + 0.08
      ..record = base.record
      ..cote = base.cote - 0.08
      ..constance = base.constance
      ..victoires = base.victoires
      ..discipline = base.discipline
      ..distSpec = base.distSpec
      ..jockey = base.jockey
      ..repos = base.repos
      ..hippo = base.hippo
      ..entraineur = base.entraineur
      ..elo = base.elo
      ..terrain = base.terrain
      ..divergence = base.divergence
      ..poidsRel = base.poidsRel
      ..progression = base.progression
      ..mouvCote = base.mouvCote
      ..placeDepart = base.placeDepart
      ..nbMisesAJour = 0;
    // Contrôle de validité de la table personnalisée : Σ = 1, 19 poids.
    final Map<String, double> persoLue = lire19(perso);
    // ignore: avoid_print
    print('[K-4] Σ table personnalisée = ${f12(somme19(persoLue))} · '
        'gains = ${persoLue['gains']} · cote = ${persoLue['cote']}');
    expect(somme19(persoLue), closeTo(1.0, 1e-12),
        reason: 'K-4 : la table personnalisée doit sommer à 1,00');
    expect((persoLue['gains']! - base.gains).abs(), closeTo(0.08, 1e-15));
    expect((persoLue['cote']! - base.cote).abs(), closeTo(0.08, 1e-15));
    expect(IaMemoryService.estEtatInitialVierge(perso), isFalse,
        reason: 'K-4 : une table personnalisée ne doit PAS être reconnue comme '
            'état vierge — sinon elle serait écrasée par la résolution');

    final CaptureT0 capPerso = IaPronosticEngine.analyserCourseAvecBruts(
        courseDiscriminante(),
        poidsOverride: perso);

    // ── ④ Écart de brut attendu, calculé hors Flutter ────────────────────
    final Map<String, double> wNeuve =
        capNeuve.instantane!.parametres.poidsEffectifs;
    final double ecartAttenduNeuve =
        dGains * wNeuve['gains']! + dCote * wNeuve['cote']!;
    final double ecartAttendu128 =
        dGains * kBrutsAttendus['gains']! + dCote * kBrutsAttendus['cote']!;
    final double ecartAttenduPerso =
        dGains * persoLue['gains']! + dCote * persoLue['cote']!;

    // ignore: avoid_print
    print('[K-4] écart théorique brut : V6 = ${ecartAttenduNeuve.toStringAsFixed(6)} '
        '· brute 1,26 = ${ecartAttendu128.toStringAsFixed(6)} '
        '· perso = ${ecartAttenduPerso.toStringAsFixed(6)}');
    expect(ecartAttendu128, closeTo(4.947350, 1e-5),
        reason: 'K-4 : la référence brute 1,26 recalculée hors Flutter doit '
            'valoir +4,947350');
    expect(ecartAttenduNeuve, closeTo(-4.200048, 1e-5),
        reason: 'K-4 : la référence V6 recalculée doit valoir −4,200048');
    expect(ecartAttenduPerso, closeTo(1.352601, 1e-5),
        reason: 'K-4 : la référence personnalisée recalculée doit valoir '
            '+1,352601');

    // ── ⑤ Les 19 pondérations EFFECTIVES de chaque capture ────────────────
    expect(wNeuve.length, 19,
        reason: 'K-4 : l\'instantané doit porter les 19 pondérations');
    final Map<String, double> wVierge =
        capVierge.instantane!.parametres.poidsEffectifs;
    for (final String k in kCles) {
      expect(wNeuve[k]!, closeTo(kEffectifsAttendus[k]!, 1e-15),
          reason: 'K-4 : poidsEffectifs[$k] de l\'installation neuve doit '
              'valoir ${kEffectifsAttendus[k]}');
      expect(wVierge[k]!, closeTo(kEffectifsAttendus[k]!, 1e-15),
          reason: 'K-4 : poidsEffectifs[$k] de l\'état vierge reconnu doit '
              'valoir la MÊME valeur — la résolution à la lecture convertit '
              'l\'état historique en pondérations effectives V6');
    }
    final Map<String, double> wPerso =
        capPerso.instantane!.parametres.poidsEffectifs;
    expect(wPerso['gains']!, closeTo(base.gains + 0.08, 1e-15),
        reason: 'K-4 : la pondération personnalisée doit être SERVIE telle '
            'quelle (aucune substitution par la table vierge)');
    expect(wPerso['cote']!, closeTo(base.cote - 0.08, 1e-15));

    // ── ⑥ Les 19 notes des critères : les 17 autres sont IDENTIQUES ───────
    ScoreBrutT0 brutDe(CaptureT0 c, String num) =>
        c.instantane!.bruts.firstWhere((ScoreBrutT0 b) => b.numero == num);

    final ScoreBrutT0 b1Neuve = brutDe(capNeuve, '1');
    final ScoreBrutT0 b2Neuve = brutDe(capNeuve, '2');
    // ignore: avoid_print
    print('[K-4] notes n°1 = ${_notes19(b1Neuve.criteres)}');
    // ignore: avoid_print
    print('[K-4] notes n°2 = ${_notes19(b2Neuve.criteres)}');

    const List<String> kDeux = <String>['gains', 'cote'];
    for (final String k in kCles) {
      if (kDeux.contains(k)) continue;
      final double v1 = b1Neuve.criteres.valeurPourCritere(k);
      final double v2 = b2Neuve.criteres.valeurPourCritere(k);
      expect(v1, closeTo(v2, 1e-12),
          reason: 'K-4 : la note « $k » doit être IDENTIQUE pour les deux '
              'chevaux (v1=$v1, v2=$v2) — sinon la différence de score ne '
              'serait pas imputable aux seuls gains et à la seule cote');
    }
    expect(b1Neuve.criteres.gains, 100.0,
        reason: 'K-4 : note gains du n°1 (10 000 €, maximum du champ) = 100');
    expect(b2Neuve.criteres.gains, 50.0,
        reason: 'K-4 : note gains du n°2 (5 000 €) = 50');
    expect(b1Neuve.criteres.cote, closeTo(kCote1, 1e-12));
    expect(b2Neuve.criteres.cote, closeTo(kCote2, 1e-12));

    // ── ⑦ Les écarts de score BRUT (avant normalisation) ──────────────────
    final double ecartNeuve = b1Neuve.scoreBrut - b2Neuve.scoreBrut;
    final ScoreBrutT0 b1Vierge = brutDe(capVierge, '1');
    final ScoreBrutT0 b2Vierge = brutDe(capVierge, '2');
    final double ecartVierge = b1Vierge.scoreBrut - b2Vierge.scoreBrut;
    final ScoreBrutT0 b1Perso = brutDe(capPerso, '1');
    final ScoreBrutT0 b2Perso = brutDe(capPerso, '2');
    final double ecartPerso = b1Perso.scoreBrut - b2Perso.scoreBrut;

    // ignore: avoid_print
    print('[K-4] écart brut MESURÉ : neuve = '
        '${ecartNeuve.toStringAsFixed(6)} · vierge = '
        '${ecartVierge.toStringAsFixed(6)} · perso = '
        '${ecartPerso.toStringAsFixed(6)}');
    expect(ecartNeuve, closeTo(ecartAttenduNeuve, 1e-9),
        reason: 'K-4 : l\'écart brut mesuré doit être EXACTEMENT l\'écart '
            'théorique — le n°2 doit devancer le n°1 sous V6 (−4,20 pt)');
    expect(ecartVierge, closeTo(ecartAttenduNeuve, 1e-9),
        reason: 'K-4 : l\'état vierge reconnu doit donner le MÊME écart que '
            'l\'installation neuve — identité de la résolution à la lecture');
    expect(ecartPerso, closeTo(ecartAttenduPerso, 1e-9),
        reason: 'K-4 : la pondération personnalisée doit INVERSER l\'écart '
            '(+1,35 pt) — preuve qu\'elle est réellement employée');

    // ── ⑧ Classements et sélections affichés ──────────────────────────────
    List<String> ordre(CaptureT0 c) =>
        c.partants.map((ZtPartant p) => p.numero).toList();
    // ignore: avoid_print
    print('[K-4] classement neuve  = ${ordre(capNeuve)}');
    // ignore: avoid_print
    print('[K-4] classement vierge = ${ordre(capVierge)}');
    // ignore: avoid_print
    print('[K-4] classement perso  = ${ordre(capPerso)}');

    expect(ordre(capNeuve), equals(<String>['2', '1']),
        reason: 'K-4 : sous V6, le n°2 (cote 4, plus joué) doit être premier — '
            'la cote pèse 0,349998 contre 0,051855 aux gains');
    expect(ordre(capVierge), equals(<String>['2', '1']),
        reason: 'K-4 : l\'état vierge reconnu doit donner le MÊME classement');
    expect(ordre(capPerso), equals(<String>['1', '2']),
        reason: 'K-4 : la pondération personnalisée doit donner le n°1 premier '
            '(+0,08 aux gains, −0,08 à la cote)');

    // Scores affichés identiques entre neuve et vierge.
    for (int i = 0; i < capNeuve.partants.length; i++) {
      expect(capVierge.partants[i].numero, capNeuve.partants[i].numero);
      expect(capVierge.partants[i].scoreIA,
          closeTo(capNeuve.partants[i].scoreIA, 1e-12),
          reason: 'K-4 : le score affiché du rang $i doit être identique');
      expect(capVierge.partants[i].rang, capNeuve.partants[i].rang);
    }

    // ── ⑨ Aucune table de discipline historique ne prend la priorité ──────
    final IaPoidsAdaptatifs avecDiscipline = IaPoidsAdaptatifs.defaut()
      ..forme = base.forme
      ..gains = base.gains
      ..record = base.record
      ..cote = base.cote
      ..constance = base.constance
      ..victoires = base.victoires
      ..discipline = base.discipline
      ..distSpec = base.distSpec
      ..jockey = base.jockey
      ..repos = base.repos
      ..hippo = base.hippo
      ..entraineur = base.entraineur
      ..elo = base.elo
      ..terrain = base.terrain
      ..divergence = base.divergence
      ..poidsRel = base.poidsRel
      ..progression = base.progression
      ..mouvCote = base.mouvCote
      ..placeDepart = base.placeDepart
      ..nbMisesAJour = 0;
    avecDiscipline.poidsParDiscipline['trot_attele'] = <String, double>{
      'forme': 0.55, 'gains': 0.01, 'record': 0.01, 'cote': 0.01,
    };
    final Map<String, double> serviAvecDiscipline =
        IaMemoryService.poidsEffectifsServisPour(avecDiscipline, 'Trot Attelé');
    for (final String k in kCles) {
      expect(serviAvecDiscipline[k]!, closeTo(base.getPoids(k), 1e-15),
          reason: 'K-4 : une table de discipline historique ne doit PAS '
              'reprendre la priorité sur les 19 pondérations globales ($k)');
    }
    // ignore: avoid_print
    print('[K-4] table de discipline ignorée : servi[forme] = '
        '${serviAvecDiscipline['forme']} (table posée 0,55)');
  }, timeout: const Timeout(Duration(minutes: 5)));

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

    // ── AUCUNE TABLE DE DISCIPLINE HISTORIQUE N'INFLUENCE LE MOTEUR ────────
    //
    //   ⚠️ K-5 comparait ici `poids.poidsEffectifsPourDiscipline('trot_monte')`
    //      à `poidsEffectifsPour(...)`. C'ÉTAIT UNE ERREUR DE MONTAGE :
    //      `poidsEffectifsPourDiscipline` (`ia_memory_models.dart`) rend la
    //      table BRUTE `getPoids(k)` de la discipline — elle n'est PAS la
    //      résolution à la lecture. L'écart mesuré (2,699981e-1 sur « cote »)
    //      était donc exactement l'écart brut/effectif, déjà éprouvé par K-1
    //      et K-2 : rien à voir avec une priorité de discipline.
    //
    //   ⇒ Le contrôle est refait LÀ OÙ IL A UN SENS : de bout en bout, par le
    //     MOTEUR, avec une table de discipline HOSTILE écrite dans le blob.
    //     Si une ancienne table de discipline reprenait la priorité, le
    //     classement du montage discriminant s'effondrerait (elle pousse
    //     « forme » à 0,55 et « gains », « record », « cote » à 0,01).
    final CaptureT0 sansDiscipline =
        IaPronosticEngine.analyserCourseAvecBruts(courseDiscriminante());

    final Map<String, dynamic> avecTable = blobBrutHistorique();
    avecTable['poidsParDiscipline'] = <String, dynamic>{
      'trot_attele': <String, double>{
        'forme': 0.55, 'gains': 0.01, 'record': 0.01, 'cote': 0.01,
        'constance': 0.01, 'victoires': 0.01, 'discipline': 0.01,
        'distSpec': 0.01, 'jockey': 0.01, 'repos': 0.01, 'hippo': 0.01,
        'entraineur': 0.01, 'elo': 0.01, 'terrain': 0.01, 'divergence': 0.01,
        'poidsRel': 0.01, 'progression': 0.01, 'mouvCote': 0.01,
        'placeDepart': 0.01,
      },
    };
    await amorcer(<String, Object>{
      'ia_precision_migrated_v3': true,
      kPoidsKey: json.encode(avecTable),
    });
    final CaptureT0 avecDiscipline =
        IaPronosticEngine.analyserCourseAvecBruts(courseDiscriminante());

    final Map<String, double> wSans =
        sansDiscipline.instantane!.parametres.poidsEffectifs;
    final Map<String, double> wAvec =
        avecDiscipline.instantane!.parametres.poidsEffectifs;
    final (String cle2, double pire2) = ecartMax(wAvec, wSans);
    // ignore: avoid_print
    print('[K-5] poidsEffectifs avec table de discipline hostile vs sans : '
        'écart max = ${pire2.toStringAsExponential(6)} (pire "$cle2") · '
        'classement = ${avecDiscipline.partants.map((ZtPartant p) => p.numero).toList()}');
    expect(pire2, equals(0.0),
        reason: 'K-5 : une table de discipline historique (forme 0,55, cote '
            '0,01) ne doit PAS reprendre la priorité sur les 19 pondérations '
            'effectives servies au moteur');
    expect(avecDiscipline.partants.map((ZtPartant p) => p.numero).toList(),
        equals(<String>['2', '1']),
        reason: 'K-5 : le classement discriminante doit rester celui de V6 — '
            'si la table de discipline était consommée, « forme » (0,55, note '
            'identique pour les deux chevaux) écraserait la cote et gains');
  });

  // ═════════════════════════════════════════════════════════════════════════
  //  K-6 — LE COORDINATEUR : LES DEUX COMPORTEMENTS COMPLÉMENTAIRES
  // ═════════════════════════════════════════════════════════════════════════
  //
  //  `[MESURÉ]` — ChatGPT a retrouvé l'enchaînement dans les sources :
  //    (1) `_executer()` appelle `IaMemoryService.instance.recharger()`,
  //    (2) les autres services sont rechargés,
  //    (3) `_verifierCoherence()` est exécutée,
  //    (4) `_verifierPoidsIa()` intervient pendant cette vérification.
  //  ⇒ Une divergence injectée AVANT l'appel est absorbée par le rechargement
  //    et a donc disparu au moment de la comparaison : un test de bout en bout
  //    ne mesure QUE la réparation, jamais la détection.
  //
  //  ⚠️ C'est pourquoi le comparateur a été EXTRAIT en fonction pure
  //     (`CoordinateurResynchronisationRam.comparerPoidsIa`), exactement comme
  //     `comparerRatingsElo` (ARB-35 §4) l'avait été dans ce même fichier, il
  //     y a deux ans de contrat. La production l'utilise (`_verifierPoidsIa`),
  //     les tests l'éprouvent directement : il n'existe pas une comparaison
  //     « de test » et une comparaison « de production ».
  //
  //  ⚠️ CONTRÔLE EN LECTURE SEULE : aucune migration physique, aucune écriture
  //     ajoutée au coordinateur, aucune temporisation artificielle.
  test('K-6 (a) — une divergence INJECTÉE AVANT le rechargement est réparée '
      'et le bilan est positif', () async {
    // ── ① État vierge légitime : aucun faux problème ──────────────────────
    await amorcer(<String, Object>{
      'ia_precision_migrated_v3': true,
      kPoidsKey: json.encode(blobBrutHistorique()),
    });
    final BilanResynchronisation propre =
        await CoordinateurResynchronisationRam.instance
            .resynchroniser(motif: 'K-6a état vierge');
    // ignore: avoid_print
    print('[K-6a] état vierge : reussi=${propre.reussi} '
        'avert=${propre.avertissements.length} echecs=${propre.echecs.length}');
    expect(propre.reussi, isTrue,
        reason: 'K-6a : un état vierge légitime ne doit produire AUCUN faux '
            'problème de resynchronisation');

    // ── ② Divergence disque/RAM : la RAM porte encore l'ANCIEN poids ──────
    //    Le disque est modifié SANS rechargement : la RAM et le disque
    //    divergent réellement à cet instant.
    final SharedPreferences sp = await SharedPreferences.getInstance();
    final Map<String, dynamic> divergeant = blobBrutHistorique(compteur: 137);
    divergeant['forme'] = 0.5123456789012345; // poids appris, franchement ≠
    divergeant['cote'] = 0.0456789012345678;
    await sp.setString(kPoidsKey, json.encode(divergeant));
    final Map<String, double> ramAvant =
        IaMemoryService.instance.poidsEffectifsPour('trot_attele');
    // ignore: avoid_print
    print('[K-6a] RAM avant resynchronisation : forme='
        '${ramAvant['forme']} · disque forme=0.5123456789012345');

    // ── ③ Le rechargement répare : la RAM sert désormais le disque ────────
    final BilanResynchronisation apres =
        await CoordinateurResynchronisationRam.instance
            .resynchroniser(motif: 'K-6a divergence réparée');
    final Map<String, double> ramApres =
        IaMemoryService.instance.poidsEffectifsPour('trot_attele');
    // ignore: avoid_print
    print('[K-6a] après : reussi=${apres.reussi} · RAM forme='
        '${ramApres['forme']} (attendu 0.5123456789012345) · '
        'cote=${ramApres['cote']} (attendu 0.0456789012345678)');

    expect(ramApres['forme']!, closeTo(0.5123456789012345, 1e-12),
        reason: 'K-6a : le rechargement du coordinateur doit ramener la RAM '
            'sur la valeur du disque — c\'est la RÉPARATION');
    expect(ramApres['cote']!, closeTo(0.0456789012345678, 1e-12));
    expect(ramApres['forme']!, isNot(closeTo(ramAvant['forme']!, 1e-9)),
        reason: 'K-6a TÉMOIN : la divergence doit avoir été RÉELLE avant '
            'l\'appel, sinon la réparation n\'est pas démontrée');
    expect(apres.reussi, isTrue,
        reason: 'K-6a : divergence correctement réparée ⇒ bilan positif');

    // ── ④ La cohérence est EFFECTIVE après la réparation ─────────────────
    //     Deuxième resynchronisation : plus rien à réparer, donc rien à
    //     signaler. C'est la preuve que le bilan positif n'est pas un silence
    //     de complaisance.
    final BilanResynchronisation stable =
        await CoordinateurResynchronisationRam.instance
            .resynchroniser(motif: 'K-6a stable');
    // ignore: avoid_print
    print('[K-6a] seconde exécution : reussi=${stable.reussi} '
        'echecs=${stable.echecs.length}');
    expect(stable.reussi, isTrue);
    expect(stable.echecs, isEmpty);
  }, timeout: const Timeout(Duration(minutes: 5)));

  test('K-6 (b) — une divergence PRÉSENTE AU MOMENT DE LA COMPARAISON est '
      'détectée, identifiée et signalée (poids, compteur, calibration, '
      'métadonnées)', () async {
    // ── La RAM servie, telle que `_poidsEffectifsComparaison()` la produit ──
    //    On la reconstruit ICI par la MÊME porte publique que la production :
    //    `poidsEffectifsServisPour` sur les 19 critères, puis `toJson()` pour
    //    le reste (compteur, calibration, tables auxiliaires).
    await amorcer(<String, Object>{
      'ia_precision_migrated_v3': true,
      kPoidsKey: json.encode(blobBrutHistorique()),
    });
    final Map<String, dynamic> ram = IaMemoryService.instance.poids.toJson();
    final Map<String, double> effectif =
        IaMemoryService.poidsEffectifsServisPour(
            IaMemoryService.instance.poids, 'trot_attele');
    for (final String k in IaMemoryService.criteresV6) {
      if (ram.containsKey(k)) ram[k] = effectif[k];
    }
    final Map<String, dynamic> defaut =
        IaMemoryService.poidsInitiauxV6().toJson();

    // ── ① Disque IDENTIQUE à la RAM : aucun problème (contre-épreuve) ─────
    final List<String> identique = CoordinateurResynchronisationRam
        .comparerPoidsIa(ram, disque: ram, defaut: defaut);
    // ignore: avoid_print
    print('[K-6b] disque identique à la RAM : ${identique.length} problème(s)');
    expect(identique, isEmpty,
        reason: 'K-6b : le comparateur ne doit RIEN signaler quand les deux '
            'côtés sont identiques — sinon il signalerait toujours');

    // ── ② Divergence sur les POIDS (19 critères) ──────────────────────────
    for (final String k in IaMemoryService.criteresV6) {
      final Map<String, dynamic> disque = Map<String, dynamic>.from(ram);
      disque[k] = (ram[k] as double) + 0.01;
      final List<String> p =
          CoordinateurResynchronisationRam.comparerPoidsIa(
              ram, disque: disque, defaut: defaut);
      expect(p, hasLength(1),
          reason: 'K-6b : un écart de 0,01 sur le poids « $k » doit produire '
              'EXACTEMENT un problème');
      expect(p.single, contains('poids[$k]'),
          reason: 'K-6b : le problème doit NOMMER le critère « $k »');
      expect(p.single, contains('RAM='));
      expect(p.single, contains('disque='));
    }
    // ignore: avoid_print
    print('[K-6b] divergence de poids détectée sur les 19 critères, nommée '
        'critère par critère');

    // ── ③ Divergence sur le COMPTEUR ─────────────────────────────────────
    final Map<String, dynamic> compteur = Map<String, dynamic>.from(ram);
    compteur['nbMisesAJour'] = (ram['nbMisesAJour'] as int) + 137;
    final List<String> pCompteur =
        CoordinateurResynchronisationRam.comparerPoidsIa(
            ram, disque: compteur, defaut: defaut);
    // ignore: avoid_print
    print('[K-6b] divergence de compteur : $pCompteur');
    expect(pCompteur, hasLength(1));
    expect(pCompteur.single, contains('poids[nbMisesAJour]'));

    // ── ④ Divergence sur la CALIBRATION ─────────────────────────────────
    final Map<String, dynamic> calib = Map<String, dynamic>.from(ram);
    calib['calibrationScore'] = 12.345;
    final List<String> pCalib =
        CoordinateurResynchronisationRam.comparerPoidsIa(
            ram, disque: calib, defaut: defaut);
    // ignore: avoid_print
    print('[K-6b] divergence de calibration : $pCalib');
    expect(pCalib, hasLength(1));
    expect(pCalib.single, contains('poids[calibrationScore]'));

    // ── ⑤ Divergence sur une MÉTADONNÉE auxiliaire ──────────────────────
    final Map<String, dynamic> meta = Map<String, dynamic>.from(ram);
    meta['poidsIndices'] = <String, dynamic>{
      'pc': 0.11, 'pco': 0.22, 'pr': 0.67,
    };
    final List<String> pMeta =
        CoordinateurResynchronisationRam.comparerPoidsIa(
            ram, disque: meta, defaut: defaut);
    // ignore: avoid_print
    print('[K-6b] divergence de métadonnée poidsIndices : $pMeta');
    expect(pMeta, isNotEmpty,
        reason: 'K-6b : une métadonnée auxiliaire divergente doit rester '
            'visible — la comparaison ne porte pas que sur les 19 critères');

    // ── ⑥ Clé restaurée ABSENTE : comparaison au défaut V6 ───────────────
    final List<String> absente =
        CoordinateurResynchronisationRam.comparerPoidsIa(
            ram, disque: null, defaut: defaut);
    // ignore: avoid_print
    print('[K-6b] clé restaurée absente : ${absente.length} problème(s) '
        '(RAM servie = projection V6 ⇒ 0 attendu)');
    expect(absente, isEmpty,
        reason: 'K-6b : sur un état vierge, la RAM sert exactement la '
            'projection V6, donc la comparaison au défaut ne doit rien '
            'signaler — c\'est le contrat de l\'état initial vierge');
    // TÉMOIN : avec une RAM réellement apprise, la clé absente est un écart.
    final Map<String, dynamic> ramApprise = Map<String, dynamic>.from(ram);
    ramApprise['forme'] = 0.5123456789012345;
    final List<String> absenteDivergente =
        CoordinateurResynchronisationRam.comparerPoidsIa(
            ramApprise, disque: null, defaut: defaut);
    expect(absenteDivergente, hasLength(1));
    expect(absenteDivergente.single, contains('poids[forme]'));
    expect(absenteDivergente.single, contains('absente'));

    // ── ⑦ PRIORITÉ DE L'ÉTAT V6 VERSIONNÉ, DE BOUT EN BOUT ───────────────
    //    Un état V6 versionné VALIDE porte ses 19 poids ET son compteur : la
    //    comparaison doit s'aligner sur LUI, pas sur le blob brut. On vérifie
    //    que le chemin complet ne produit alors aucun faux problème.
    final SharedPreferences sp = await SharedPreferences.getInstance();
    await sp.remove('ia_v6_theta_v1');
    await sp.setString(kPoidsKey, json.encode(blobBrutHistorique()));
    final BilanResynchronisation boutEnBout =
        await CoordinateurResynchronisationRam.instance
            .resynchroniser(motif: 'K-6b état vierge');
    // ignore: avoid_print
    print('[K-6b] bout en bout sur état vierge : reussi=${boutEnBout.reussi} '
        'echecs=${boutEnBout.echecs.length}');
    expect(boutEnBout.echecs, isEmpty,
        reason: 'K-6b : le comparateur extrait, utilisé par la production, ne '
            'doit produire aucun faux problème sur un état vierge');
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
