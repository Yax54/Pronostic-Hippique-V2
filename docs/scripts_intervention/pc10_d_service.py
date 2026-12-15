# PC-10 second temps — service ROI : effectifs corrigés + bilan aux rapports officiels ;
# Laboratoire : ROI sur tous les paris simulés. Ancres comptées.
import sys
R = '/home/user/flutter_app/'
ops = []; F = {}
def sub(s, a, b, n=1, nom=''):
    c = s.count(a); ops.append((nom or a[:40].replace('\n', ' '), c, n))
    return s.replace(a, b) if c == n else s

# ── 1. roi_value_service.dart ───────────────────────────────────────────────
p = 'lib/services/roi_value_service.dart'
s = open(R + p, encoding='utf-8').read()
s = sub(s, '''//  ★ v10.46 — Module 100% LECTURE SEULE
//
//  ⚠️ AUCUNE ÉCRITURE dans IaMemoryService, poids, pronostics ou SharedPreferences
''', '''//  ★ v10.46 — Module en LECTURE SEULE sur l'IA
//
//  ⚠️ AUCUNE ÉCRITURE dans IaMemoryService, poids ou pronostics.
//  ★ PC-10 : le ROI aux rapports officiels LIT le dépôt des résultats
//  officiels. Seule `completerRapportsOfficiels`, déclenchée par une action
//  explicite de l'utilisateur, fait écrire ce dépôt — par la chaîne
//  financière officielle, dont c'est le rôle — et jamais la mémoire de l'IA.
''', nom='entete')
s = sub(s, '''import '../models/roi_value_models.dart';
import 'ia_memory_service.dart';
import 'ia_memory_models.dart';
''', '''import '../models/roi_value_models.dart';
import 'chaine_financiere_officielle.dart'
    show entreeOfficielleServiable, obtenirResultatOfficiel;
import 'finance_simulateur_officiel.dart';
import 'ia_memory_service.dart';
import 'ia_memory_models.dart';
import 'resultat_officiel_repository.dart';

/// Bilan aux rapports officiels d'un groupe (discipline ou type de pari).
class RoiOfficielParGroupe {
  final String label;
  final BilanFinancierSimule bilan;
  const RoiOfficielParGroupe({required this.label, required this.bilan});
}

/// Compte rendu d'une récupération de rapports officiels demandée par
/// l'utilisateur.
class CompletementOfficiel {
  /// Courses interrogées sur le réseau (une tentative chacune).
  final int tentees;

  /// Courses dont le résultat officiel est désormais conservé et servable.
  final int obtenues;

  /// Courses encore sans résultat servable et non interrogées (plafond).
  final int restantes;
  const CompletementOfficiel({
    required this.tentees,
    required this.obtenues,
    required this.restantes,
  });
}

/// Nombre maximal de courses interrogées par demande : garde technique contre
/// une rafale de requêtes, sans effet sur le calcul.
const int kPlafondRecuperationOfficielle = 40;

String libelleRoiOfficiel(BilanFinancierSimule b) {
  final r = b.roi;
  if (r == null) return 'indéterminé';
  return '${r >= 0 ? '+' : ''}${r.toStringAsFixed(1)}%';
}

String libelleNetOfficiel(BilanFinancierSimule b) => b.nbDetermines == 0
    ? 'indéterminé'
    : '${b.resultatNet >= 0 ? '+' : ''}${b.resultatNet.toStringAsFixed(2)} €';

const String kMentionRoiOfficiel =
    "ROI aux rapports officiels : pour chaque pari conseillé, 1 € (1 € + 1 € "
    "pour un Gagnant+Placé) sur la combinaison unitaire des premiers du "
    "classement IA, dans l'ordre de l'IA ; le montant reversé est calculé par "
    "le moteur de gains sur les rapports définitifs PMU conservés. Un pari "
    "dont le résultat officiel n'est pas conservé ou pas établi est "
    "INDÉTERMINÉ : il n'entre ni dans les mises ni dans le ROI. « Gagné » "
    "signifie ici payé par le PMU ; le taux de réussite suit le critère de bon "
    "conseil de l'IA, qui diffère pour les paris à plusieurs chevaux.";
''', nom='imports')

s = sub(s, '''  /// Validation métier stricte via le wrapper public existant.
  bool _estBon(IaPronostic p) =>
      IaMemoryService.instance.estBonConseil(p, p.typePariConseille ?? '');
''', '''  /// Validation métier stricte via le wrapper public existant.
  bool _estBon(IaPronostic p) =>
      IaMemoryService.instance.estBonConseil(p, p.typePariConseille ?? '');

  /// ★ PC-10 — vrai si le dividende Gagnant de la course a été relevé.
  ///
  /// `cotesPmuParNumero` est rempli APRÈS la course depuis le rapport
  /// E_SIMPLE_GAGNANT, qui ne publie que le gagnant : la carte porte le
  /// dividende du vainqueur, pas une cote par cheval. Le critère est donc la
  /// présence de la carte (indépendante du sort du favori), et non la présence
  /// d'une valeur pour le favori (qui n'existe que s'il a gagné).
  bool _dividendeGagnantReleve(IaPronostic p) =>
      p.cotesPmuParNumero.isNotEmpty || p.coteFavoriPmu != null;

  // ════════════════════════════════════════════════════════════════════════════
  //  ★ PC-10 — ROI AUX RAPPORTS OFFICIELS (tous types de pari)
  //
  //  Aucun calcul financier ici : chaque pari est résolu par le simulateur
  //  officiel, donc par le moteur de gains, sur les rapports conservés.
  // ════════════════════════════════════════════════════════════════════════════

  /// Charge le dépôt des résultats officiels (lecture). À appeler avant
  /// l'affichage ; sans cela tous les paris sont indéterminés.
  Future<void> chargerDepotOfficiel() =>
      ResultatOfficielRepository.instance.charger();

  ResultatFinancierSimule _simulerOfficiel(IaPronostic p) {
    final type = p.typePariConseille ?? '';
    final nb = FinanceSimulateurOfficiel.nbNumerosPourType(type);
    // Les N premiers du classement IA, dans l'ordre de l'IA. Un numéro
    // illisible ou une sélection trop courte ne sont pas complétés.
    final bruts = p.topNIA.take(nb).map(int.tryParse).toList();
    final numeros = (bruts.length < nb || bruts.contains(null))
        ? const <int>[]
        : bruts.cast<int>();
    if (type == 'Gagnant+Placé') {
      if (numeros.isEmpty) {
        return ResultatFinancierSimule(
          courseKey: p.courseKey,
          typePari: type,
          numerosJoues: const <int>[],
          mise: 2.0,
          sort: SortPariSimule.nonDeterminee,
          motifIndetermination: 'aucun numéro joué',
        );
      }
      // Règle protégée : une mise PAR composante.
      return FinanceSimulateurOfficiel.simulerGagnantPlaceConserve(
        courseKey: p.courseKey,
        numero: numeros.first,
        miseGagnant: 1.0,
        misePlace: 1.0,
      );
    }
    return FinanceSimulateurOfficiel.simulerPariConserve(
      courseKey: p.courseKey,
      typePari: type,
      numerosJoues: numeros,
      mise: 1.0,
    );
  }

  /// Un résultat par pari conseillé du périmètre (abstentions exclues).
  List<ResultatFinancierSimule> parisOfficiels(RoiValueFilters filters) => [
        for (final p in _filtrer(filters))
          if ((p.typePariConseille ?? '') != 'À surveiller')
            _simulerOfficiel(p),
      ];

  BilanFinancierSimule bilanOfficiel(RoiValueFilters filters) =>
      BilanFinancierSimule.depuis(parisOfficiels(filters));

  List<RoiOfficielParGroupe> bilanOfficielParDiscipline(RoiValueFilters base) =>
      [
        for (final d in const ['Plat', 'Trot', 'Obstacle'])
          RoiOfficielParGroupe(
            label: d,
            bilan: bilanOfficiel(base.copyWith(discipline: d)),
          ),
      ];

  List<RoiOfficielParGroupe> bilanOfficielParTypePari(RoiValueFilters base) => [
        for (final t in kTypesPariRoi)
          RoiOfficielParGroupe(
            label: t,
            bilan: bilanOfficiel(
                base.copyWith(typePari: t, discipline: 'Toutes')),
          ),
      ];

  /// Clés des courses du périmètre sans résultat officiel servable.
  List<String> coursesSansRapportOfficiel(RoiValueFilters filters) {
    final repo = ResultatOfficielRepository.instance;
    final vues = <String>{};
    final out = <String>[];
    for (final p in _filtrer(filters)) {
      if ((p.typePariConseille ?? '') == 'À surveiller') continue;
      if (!vues.add(p.courseKey)) continue;
      final identite = IdentiteCoursePmu.depuisCourseKey(p.courseKey);
      if (identite == null || !identite.estValide) continue; // irrécupérable
      final e = repo.estCharge ? repo.entreePourIdentite(identite) : null;
      if (e != null && entreeOfficielleServiable(e)) continue;
      out.add(p.courseKey);
    }
    return out;
  }

  /// Demande au PMU les rapports officiels manquants du périmètre : UNE
  /// tentative par course, au plus [plafond] courses. Action explicite de
  /// l'utilisateur ; rien n'est écrit dans la mémoire de l'IA.
  Future<CompletementOfficiel> completerRapportsOfficiels(
    RoiValueFilters filters, {
    int plafond = kPlafondRecuperationOfficielle,
  }) async {
    await chargerDepotOfficiel();
    final manquantes = coursesSansRapportOfficiel(filters);
    var tentees = 0, obtenues = 0;
    for (final cle in manquantes.take(plafond)) {
      final identite = IdentiteCoursePmu.depuisCourseKey(cle)!;
      tentees++;
      final r = await obtenirResultatOfficiel(
        identite: identite,
        autoriserReseau: true,
      );
      if (r.estDisponible) obtenues++;
    }
    return CompletementOfficiel(
      tentees: tentees,
      obtenues: obtenues,
      restantes: manquantes.length - tentees,
    );
  }
''', nom='bloc officiel')

s = sub(s, '''    int    nbParisRoi = 0;
    int    gagnants   = 0;
    int    perdants   = 0;
    int    outsiders  = 0;
    double mises      = 0;
    double retours    = 0;
    double sommeCoteG = 0;
''', '''    int    nbParisRoi = 0;
    int    gagnants   = 0;
    int    perdants   = 0;
    int    outsiders  = 0;
    double mises      = 0;
    double retours    = 0;
    double sommeCoteG = 0;
    int    nbCotesG   = 0; // gagnants dont le dividende est connu
''', nom='compteur cotes')

s = sub(s, '''      final cote = _coteFavori(p);
      if (cote == null) continue; // pas de cote = exclu du ROI

      nbParisRoi++;
      mises += 1.0;
      // ★ PC-10 (BL2-A12) : la cote GAGNANT du favori n'est le retour que d'un
      //   Simple Gagnant. Pour les autres types, le pari est compté (gagné /
      //   perdu, taux de réussite) mais AUCUN montant n'est fabriqué.
      final chiffrable = estTypeChiffrableSurCote(p.typePariConseille);
      if (chiffrable) {
        nbChiffrables++;
        misesChiffrables += 1.0;
      }

      final gagne = _estBon(p);
      if (gagne) {
        gagnants++;
        if (chiffrable) retours += cote;
        sommeCoteG += cote;
        if (cote >= 8.0) outsiders++;
      } else {
        perdants++;
      }
    }
''', '''      // ★ PC-10 (second temps) — EFFECTIF CORRIGÉ.
      //
      //   AVANT : `if (cote == null) continue;`. Or la « cote » du favori
      //   n'existe que s'il a GAGNÉ (dividende du vainqueur, relevé après la
      //   course) : tout pari perdu sortait du décompte. « Paris ROI »,
      //   gagnants / perdants, taux de réussite et ROI ne portaient que sur
      //   les courses gagnées par le favori (EF-01, EF-02).
      //
      //   APRÈS : tout pari conseillé dont le résultat est connu est compté.
      //   Le montant, lui, n'est chiffré que si le dividende Gagnant de la
      //   course a été relevé — critère indépendant du sort du favori.
      final cote = _coteFavori(p);

      nbParisRoi++;
      mises += 1.0;

      final gagne = _estBon(p);
      if (gagne) {
        gagnants++;
        if (cote != null) {
          sommeCoteG += cote;
          nbCotesG++;
          if (cote >= 8.0) outsiders++;
        }
      } else {
        perdants++;
      }

      // ★ PC-10 (BL2-A12) : le dividende GAGNANT n'est le retour que d'un
      //   Simple Gagnant. Les autres types sont chiffrés par le bilan aux
      //   rapports officiels (`bilanOfficiel`), jamais ici.
      if (estTypeChiffrableSurCote(p.typePariConseille) &&
          _dividendeGagnantReleve(p)) {
        if (!gagne) {
          nbChiffrables++;
          misesChiffrables += 1.0; // mise perdue
        } else if (cote != null) {
          nbChiffrables++;
          misesChiffrables += 1.0;
          retours += cote;
        }
        // Gagné sans dividende lisible : montant inconnu, pari non chiffré.
      }
    }
''', nom='effectif')
s = sub(s, "      coteMoyenneGagnants:  gagnants == 0 ? 0.0 : sommeCoteG / gagnants,",
        "      coteMoyenneGagnants:  nbCotesG == 0 ? 0.0 : sommeCoteG / nbCotesG,", nom='cote moyenne')
s = sub(s, '''    const types = [
      'Simple Gagnant', 'Simple Placé',
      'Couplé Gagnant', 'Couplé Placé',
      'Tiercé', 'Quarté+', 'Quinté+',
    ];
    return types.map((t) => RoiByGroup(''', '''    return kTypesPariRoi.map((t) => RoiByGroup(''', nom='types')
F[p] = s

# ── 2. roi_value_models.dart ────────────────────────────────────────────────
p = 'lib/models/roi_value_models.dart'
s = open(R + p, encoding='utf-8').read()
s = sub(s, '''  final int    nbCourses;           // nb pronostics avec résultat dans le filtre
  final int    nbParisRoi;          // nb avec cote disponible (base ROI)
  final double mises;               // toujours = nbParisRoi × 1 €
  final double retours;             // somme des cotes gagnantes
''', '''  final int    nbCourses;           // nb pronostics avec résultat dans le filtre
  // ★ PC-10 : paris conseillés dont le résultat est connu, GAGNÉS OU PERDUS.
  //   (Avant : seulement ceux dont le favori avait un dividende, c.-à-d. ceux
  //   qu'il avait gagnés.) Base du taux de réussite, PAS du ROI.
  final int    nbParisRoi;
  final double mises;               // toujours = nbParisRoi × 1 €
  final double retours;             // somme des dividendes Gagnant encaissés
''', nom='doc champs')
s = sub(s, '''// NON FAIT ICI : le branchement sur les rapports officiels
// (`finance_simulateur_officiel.dart`), qui chiffrerait tous les types.
''', '''// Les autres types sont chiffrés par le bilan aux rapports officiels
// (`RoiValueService.bilanOfficiel`, via `finance_simulateur_officiel.dart`).
//
// ★ RECTIFICATION (PC-10, second temps). La première version de ce bloc
// présentait la valeur comme une « cote lue avant la course ». C'est faux :
// `cotesPmuParNumero` est rempli APRÈS la course depuis le rapport
// E_SIMPLE_GAGNANT (`analyserRapportsPmu`), c'est le DIVIDENDE DÉFINITIF du
// gagnant. Ce n'est donc pas une estimation ; en revanche il n'existe que pour
// le vainqueur, d'où la correction d'effectif faite dans le service.

/// Types de pari ventilés par le ROI. « Gagnant+Placé » y figure : l'IA le
/// conseille, et son absence faisait disparaître ces paris de la ventilation.
const List<String> kTypesPariRoi = <String>[
  'Simple Gagnant', 'Simple Placé', 'Gagnant+Placé',
  'Couplé Gagnant', 'Couplé Placé',
  'Tiercé', 'Quarté+', 'Quinté+',
];
''', nom='rectification')
s = sub(s, '''const String kMentionRoiEstime =
    "ROI et gain net ESTIMÉS, sur les Simple Gagnant seulement : retour = cote "
    "du cheval lue avant la course, qui n'est pas le rapport définitif. Les "
    "autres types de pari (Placé, Gagnant+Placé, Couplé, Tiercé, Quarté+, "
    "Quinté+) ne sont pas chiffrés : leur rapport ne se déduit pas d'une cote. "
    "Leur taux de réussite reste affiché.";''', '''const String kMentionRoiEstime =
    "ROI Simple Gagnant au dividende conservé : 1 € sur le favori IA, retour = "
    "dividende Gagnant relevé après la course et conservé avec le pronostic ; "
    "un pari perdu compte pour sa mise. Seules les courses dont ce dividende a "
    "été relevé sont chiffrées. Les autres types de pari ne sont pas chiffrés "
    "ici : voir le ROI aux rapports officiels.";''', nom='mention')
F[p] = s

# ── 3. simulation_service.dart (Laboratoire) ────────────────────────────────
p = 'lib/services/simulation_service.dart'
s = open(R + p, encoding='utf-8').read()
s = sub(s, '''import '../models/simulation_models.dart';
import '../services/ia_memory_service.dart';
''', '''import '../models/simulation_models.dart';
import '../services/finance_simulateur_officiel.dart';
import '../services/ia_memory_service.dart';
''', nom='labo import')
s = sub(s, '''//  ROI simulé :
//   1. coteFavoriPmu du pronostic si disponible (dividende officiel PMU)
//   2. sinon score cote brut converti approximativement
//   3. sinon exclu du calcul ROI
''', '''//  ROI simulé (★ PC-10) : 1 € en Simple Gagnant sur le favori simulé.
//   1. résultat officiel conservé → moteur de gains officiel (lecture seule) ;
//   2. sinon dividende Gagnant relevé après la course : encaissé si le favori
//      simulé a gagné, mise perdue sinon ;
//   3. sinon course exclue du ROI (aucun dividende relevé).
''', nom='labo entete')
s = sub(s, '''      // ROI
      final dividende = _dividendePourNumero(prono, favori, simu: simu);
      if (dividende != null && dividende > 0) {
        miseTotal   += 1.0;
        nbRoi++;
        if (top1Real == favori) {
          // Pari gagnant : on reçoit le dividende pour 1€ misé
          retourTotal += dividende;
        }
        // Pari perdu : retourTotal += 0 (on a misé 1€ qu'on perd)
      }
    }
''', '''      // ROI — ★ PC-10 (second temps).
      //
      //   AVANT : la course n'entrait dans le ROI que si le favori simulé
      //   avait un « dividende ». Or le dividende conservé est celui du
      //   VAINQUEUR : seules les courses gagnées par le favori simulé étaient
      //   comptées, et le ROI ne pouvait pas être négatif (EF-03).
      //
      //   APRÈS : (1) résultat officiel conservé → moteur officiel ;
      //   (2) sinon, dividende Gagnant relevé pour la course → encaissé si le
      //   favori simulé a gagné, mise perdue sinon ; (3) sinon, exclue.
      final numFavori = int.tryParse(favori);
      final officiel = numFavori == null
          ? null
          : FinanceSimulateurOfficiel.simulerPariConserve(
              courseKey: prono.courseKey,
              typePari: 'Simple Gagnant',
              numerosJoues: <int>[numFavori],
              mise: 1.0,
            );
      if (officiel != null && officiel.estDetermine) {
        miseTotal += 1.0;
        nbRoi++;
        retourTotal +=
            (officiel.gain ?? 0.0) + (officiel.remboursement ?? 0.0);
      } else if (prono.cotesPmuParNumero.isNotEmpty ||
          prono.coteFavoriPmu != null) {
        if (top1Real != favori) {
          miseTotal += 1.0; // mise perdue
          nbRoi++;
        } else {
          final dividende = _dividendePourNumero(prono, favori, simu: simu);
          if (dividende != null && dividende > 0) {
            miseTotal += 1.0;
            nbRoi++;
            retourTotal += dividende;
          }
          // Gagné sans dividende lisible : montant inconnu, course exclue.
        }
      }
    }
''', nom='labo roi')
F[p] = s

for o in ops: print(o)
if any(c != n for _, c, n in ops):
    print('AUCUNE ÉCRITURE'); sys.exit(1)
for p, s in F.items(): open(R + p, 'w', encoding='utf-8').write(s)
print('ÉCRIT', list(F))
