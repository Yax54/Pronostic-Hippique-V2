// ══════════════════════════════════════════════════════════════════════════════
//  roi_value_service.dart — Service ROI / Value Analytics
//  ★ v10.46 — Module en LECTURE SEULE sur l'IA
//
//  ⚠️ AUCUNE ÉCRITURE dans IaMemoryService, poids ou pronostics.
//  ★ PC-10 : le ROI aux rapports officiels LIT le dépôt des résultats
//  officiels. Seule `completerRapportsOfficiels`, déclenchée par une action
//  explicite de l'utilisateur, fait écrire ce dépôt — par la chaîne
//  financière officielle, dont c'est le rôle — et jamais la mémoire de l'IA.
//  Source de données : IaMemoryService.instance.pronosticsAvecResultat
//  Validation : IaMemoryService.instance.estBonConseil() (wrapper public existant)
//
//  Champs IaPronostic utilisés (vérifiés) :
//    courseKey, nomCourse, hippodrome, discipline, datePronostic
//    typePariConseille, confiancePredite, resultatsReels
//    coteFavoriPmu, cotesPmuParNumero (Map<String,double>)
//    arriveeReelle, rangFavoriIaDansArrivee
//    topNIA (getter), scoresIA (Map<String,double>)
//    scoresCriteres (Map<String,ScoresCriteres>) → .divergence
// ══════════════════════════════════════════════════════════════════════════════

import '../models/roi_value_models.dart';
// ★ PC-15 / BL2-A22 — mécanisme commun de filtrage temporel (comparaisons au
//   jour près, bornes incluses). Aucune comparaison de dates locale ici.
import '../utils/date_utils.dart' show dateDansPeriodeStable, debutJour, finJour;
import 'chaine_financiere_officielle.dart'
    show entreeOfficielleServiable, obtenirResultatOfficiel;
import 'finance_simulateur_officiel.dart';
// ★ É10 / E10-L3-19 — INTERVALLE DE CONFIANCE DU ROI OFFICIEL (PC-11).
//   Le module est PUR (aucune lecture, aucune écriture, aucune horloge) et
//   porte DÉJÀ la graine fixe, le nombre de rééchantillonnages et le refus
//   sous l'effectif minimal. On ne réécrit ni le tirage, ni les quantiles.
import 'laboratoire/outils_statistiques_pc11.dart';
import 'ia_memory_service.dart';
import 'ia_memory_models.dart';
import 'resultat_officiel_repository.dart';

/// Bilan aux rapports officiels d'un groupe (discipline ou type de pari).
class RoiOfficielParGroupe {
  final String label;
  final BilanFinancierSimule bilan;

  /// ★ É10 / E10-L3-19 — intervalle de confiance bootstrap du ROI officiel du
  /// groupe, calculé par le module PC-11.
  ///
  /// `null` quand le groupe n'a pas été bâti avec intervalle (ventilation par
  /// discipline) — jamais un intervalle inventé. Quand il est présent et
  /// indisponible, il porte son MOTIF et son effectif : le widget l'affiche.
  final IntervalleConfiance? intervalleRoi;

  const RoiOfficielParGroupe({
    required this.label,
    required this.bilan,
    this.intervalleRoi,
  });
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

/// Mise en forme d'un RAPPORT (0,90 = +90 %) — virgule signée, 1 décimale.
///
/// ⚠️ Ce n'est pas un calcul statistique : les bornes sont DÉJÀ calculées par
///    PC-11. Ici on ne fait que multiplier par 100 pour l'affichage et choisir
///    le signe, exactement comme [libelleRoiOfficiel] le fait pour le ROI.
String _libelleRapportRoi(double rapport) {
  final p = rapport * 100.0;
  return '${p >= 0 ? '+' : ''}${p.toStringAsFixed(1)}%';
}

/// ★ É10 / E10-L3-19 — libellé de l'intervalle de confiance du ROI officiel.
///
/// Le widget ne calcule RIEN : bornes, niveau, effectif et motif sont lus dans
/// l'`IntervalleConfiance` rendu par le service.
///
/// Une indisponibilité est DITE (motif + effectif) : un intervalle absent ne
/// doit jamais être laissé vide, où il se lirait comme « pas d'incertitude ».
String libelleIntervalleRoiOfficiel(IntervalleConfiance ic) {
  if (!ic.estDisponible) {
    final String motif = ic.motifIndisponibilite == kMotifEffectifInsuffisant
        ? 'effectif insuffisant'
        : ic.motifIndisponibilite ?? kMotifAucuneObservation;
    return 'IC indisponible — $motif (${ic.effectif} pari(s) chiffré(s))';
  }
  final String niveau = (ic.niveau * 100).round().toStringAsFixed(0);
  return 'IC $niveau % : [${_libelleRapportRoi(ic.borneBasse!)} ; '
      '${_libelleRapportRoi(ic.borneHaute!)}] · ${ic.effectif} paris';
}

const String kMentionRoiOfficiel =
    "ROI aux rapports officiels : pour chaque pari conseillé, 1 € (1 € + 1 € "
    "pour un Gagnant+Placé) sur la combinaison unitaire des premiers du "
    "classement IA, dans l'ordre de l'IA ; le montant reversé est calculé par "
    "le moteur de gains sur les rapports définitifs PMU conservés. Un pari "
    "dont le résultat officiel n'est pas conservé ou pas établi est "
    "INDÉTERMINÉ : il n'entre ni dans les mises ni dans le ROI. « Gagné » "
    "signifie ici payé par le PMU ; le taux de réussite suit le critère de bon "
    "conseil de l'IA, qui diffère pour les paris à plusieurs chevaux.";

class RoiValueService {
  RoiValueService._();
  static final RoiValueService instance = RoiValueService._();

  // ════════════════════════════════════════════════════════════════════════════
  //  FILTRAGE — applique discipline / période / typePari
  //
  //  ★ A4-4 (portée corrigée) : le filtre ne porte plus sur les ABSTENTIONS.
  //  Il ne restait plus que l'exclusion des données INVALIDES (« Inconnu » /
  //  type vide), qui n'ont jamais été un pari conseillé et ne peuvent donc
  //  figurer dans aucune analyse.
  //
  //  L'exclusion des abstentions du ROI FINANCIER n'est plus faite ici mais
  //  dans `calculerResume()`, seul endroit qui engage une mise virtuelle.
  //  Motif : ce filtre-ci est partagé par 4 méthodes. Appliqué aux quatre, il
  //  privait `detecterValue`, `analyserOutsiders` et `detecterFauxFavoris` de
  //  pronostics « À surveiller » qu'aucune formule financière ne concerne.
  //  Le restreindre à `calculerResume` conserve la correction métier du ROI
  //  tout en préservant l'accès aux autres analyses.
  // ════════════════════════════════════════════════════════════════════════════

  List<IaPronostic> _filtrer(RoiValueFilters f) {
    // ★ CORRECTION BLOC 1 (BL1-A10) — le ROI doit porter sur l'historique
    //   réellement conservé, pas sur une tranche glissante de 600 courses.
    final all = IaMemoryService.instance.historiqueCompletAvecResultat;

    return all.where((p) {
      // ── ★ A4-4 : exclusion des données INVALIDES ──────────────────────────
      // « Inconnu » et un type vide ne sont pas des paris conseillés mais des
      // données non exploitables : elles sont écartées de toutes les analyses.
      // « À surveiller » est VOLONTAIREMENT ABSENT de ce filtre (voir l'en-tête
      // ci-dessus et le garde-fou placé dans calculerResume).
      final typePariProno = p.typePariConseille ?? '';
      if (typePariProno.isEmpty || typePariProno == 'Inconnu') {
        return false;
      }

      // ── Discipline ────────────────────────────────────────────────────────
      if (f.discipline != 'Toutes') {
        final disc = p.discipline.toLowerCase();
        final filtre = f.discipline.toLowerCase();
        // Mapping souple : 'trot' couvre 'trot attelé' et 'trot monté'
        if (filtre == 'trot') {
          if (!disc.contains('trot') && !disc.contains('att') && !disc.contains('mont')) {
            return false;
          }
        } else if (filtre == 'obstacle') {
          if (!disc.contains('haies') && !disc.contains('obstacle') &&
              !disc.contains('steeple') && !disc.contains('cross')) {
            return false;
          }
        } else {
          // 'Plat'
          if (!disc.contains(filtre)) return false;
        }
      }

      // ── Type de pari ──────────────────────────────────────────────────────
      if (f.typePari != 'Tous') {
        if ((p.typePariConseille ?? '') != f.typePari) return false;
      }

      // ── Période ───────────────────────────────────────────────────────────
      // ★ PC-15 / BL2-A22 — MÉCANISME COMMUN DE FILTRAGE TEMPOREL.
      //   AVANT : `DateTime.now().subtract(Duration(days: 7|30))` — fenêtre
      //   GLISSANTE À L'HEURE près. Un pronostic daté du 1er jour de la
      //   fenêtre mais d'une heure antérieure à l'heure de consultation était
      //   EXCLU, alors qu'il appartient bien aux « 7 derniers jours » au sens
      //   calendaire. Le résultat changeait donc avec l'HEURE d'ouverture de
      //   l'écran. On passe par `dateDansPeriodeStable` (`lib/utils/date_utils.dart`),
      //   qui compare AU JOUR près, bornes incluses, comme le calendrier et
      //   l'IA Stats. Règles validées appliquées :
      //     • 'aujourdhui' → [debutJour(now), finJour(now)] (temps réel) ;
      //     • '7j'         → aujourd'hui + les 6 jours précédents ;
      //     • '30j'        → aujourd'hui + les 29 jours précédents ;
      //     • 'perso'      → bornes fournies, INCLUSES ;
      //     • 'complet'    → aucune restriction (totalité des données admissibles).
      //   ★ CORRECTION PC-15 (2ᵉ passe) — PÉRIODE PERSONNALISÉE INCOMPLÈTE.
      //   La 1ʳᵉ passe laissait `debut`/`fin` à `null` quand une borne
      //   manquait, donc n'appliquait AUCUNE restriction : l'utilisateur qui
      //   choisissait « Personnalisé » sans avoir encore ses deux dates voyait
      //   silencieusement des statistiques portant sur TOUT l'historique,
      //   présentées comme étant SA période. C'est un résultat faux sous une
      //   étiquette juste. Désormais : une période personnalisée incomplète ne
      //   retient AUCUNE donnée (ensemble vide), et l'écran l'annonce
      //   explicitement au lieu d'afficher des chiffres trompeurs.
      if (!roiPeriodeRetient(f, p.datePronostic)) return false;

      return true;
    }).toList();
  }

  /// ★ PC-15 / BL2-A22 — FILTRE DE PÉRIODE, FONCTION PURE (testable sans état).
  ///
  /// Règles validées, bornes **incluses**, comparaison AU JOUR près (via
  /// [dateDansPeriodeStable]) :
  ///   • `complet`    → tout est retenu (aucune restriction) ;
  ///   • `aujourdhui` → la seule journée en cours (temps réel) ;
  ///   • `7j`         → aujourd'hui + les 6 jours précédents ;
  ///   • `30j`        → aujourd'hui + les 29 jours précédents ;
  ///   • `perso`      → [debutPerso, finPerso] incluses — et si une borne
  ///                    manque, **rien** n'est retenu (ensemble vide) plutôt
  ///                    que de retomber sur tout l'historique ;
  ///   • période inconnue → rien n'est retenu (on n'applique pas un filtre
  ///                    qu'on ne sait pas lire).
  ///
  /// [maintenant] est injectable pour rendre les tests déterministes.
  static bool roiPeriodeRetient(
    RoiValueFilters f,
    DateTime date, {
    DateTime? maintenant,
  }) {
    final now = maintenant ?? DateTime.now();

    switch (f.periode) {
      case 'complet':
        return true;
      case 'aujourdhui':
        return dateDansPeriodeStable(
          date:  date,
          debut: debutJour(now),
          fin:   finJour(now),
        );
      case '7j':
        return dateDansPeriodeStable(
          date:  date,
          debut: debutJour(now).subtract(const Duration(days: 6)),
          fin:   finJour(now),
        );
      case '30j':
        return dateDansPeriodeStable(
          date:  date,
          debut: debutJour(now).subtract(const Duration(days: 29)),
          fin:   finJour(now),
        );
      case 'perso':
        if (!f.persoComplete) return false; // incomplète → aucune donnée
        return dateDansPeriodeStable(
          date:  date,
          debut: debutJour(f.debutPerso!),
          fin:   finJour(f.finPerso!),
        );
      default:
        return false; // période inconnue → aucune donnée
    }
  }

  // ════════════════════════════════════════════════════════════════════════════
  //  HELPERS — champs réels IaPronostic
  // ════════════════════════════════════════════════════════════════════════════

  /// Cote du favori IA : d'abord cotesPmuParNumero[favoriIa], sinon coteFavoriPmu.
  /// Retourne null si aucune cote fiable disponible.
  double? _coteFavori(IaPronostic p) {
    final favori = p.favoriIA; // numéro String du favori IA
    if (favori != null && p.cotesPmuParNumero.isNotEmpty) {
      final c = p.cotesPmuParNumero[favori];
      if (c != null && c > 1.0) return c;
    }
    final pmu = p.coteFavoriPmu;
    if (pmu != null && pmu > 1.0) return pmu;
    return null;
  }

  /// Score IA du favori (scoresIA[favoriIA], 0-100).
  double _scoreIaFavori(IaPronostic p) {
    final favori = p.favoriIA;
    if (favori == null) return 0.0;
    return p.scoresIA[favori] ?? 0.0;
  }

  /// Divergence forme/cote du favori IA (scoresCriteres[favoriIA].divergence, 0-100).
  /// 50 = neutre, >50 = IA plus optimiste que le marché.
  double _divergenceFavori(IaPronostic p) {
    final favori = p.favoriIA;
    if (favori == null) return 50.0;
    return p.scoresCriteres[favori]?.divergence ?? 50.0;
  }

  /// Label date lisible depuis datePronostic.
  String _dateLabel(IaPronostic p) {
    final d = p.datePronostic;
    return '${d.day.toString().padLeft(2, '0')}/'
           '${d.month.toString().padLeft(2, '0')}/'
           '${d.year}';
  }

  /// Validation métier stricte via le wrapper public existant.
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

  // ════════════════════════════════════════════════════════════════════════════
  //  ★ É10 / E10-L3-19 — INTERVALLE DE CONFIANCE DU ROI OFFICIEL
  //
  //  ── CE QUI EST INTERVALLÉ, AU SENS STRICT ────────────────────────────────
  //  Le ROI officiel est un RAPPORT DE SOMMES :
  //      ROI = Σ résultat net / Σ mises engagées × 100
  //  (`BilanFinancierSimule.roi`). L'intervalle est donc le bootstrap de CE
  //  rapport : on rééchantillonne conjointement chaque `resultatNet` et SA
  //  mise, puis on recalcule le rapport des sommes. Substituer une moyenne de
  //  rendements individuels changerait la définition dès que les mises
  //  diffèrent (un Gagnant+Placé mise 2 €, les autres 1 €).
  //
  //  ── CE QUI N'EST PAS CHANGÉ ─────────────────────────────────────────────
  //  Aucun montant, aucune mise, aucun gain, aucune résolution financière : les
  //  observations sont lues dans `parisOfficiels`, exactement celles dont
  //  `BilanFinancierSimule.depuis` fait la somme. Seuls les paris DÉTERMINÉS
  //  entrent (un indéterminé n'est ni gagné ni perdu : il est hors mises).
  //
  //  ── POURQUOI PAS WILSON ─────────────────────────────────────────────────
  //  `intervalleWilson` porte sur une PROPORTION (succès / effectif) et son
  //  en-tête dit explicitement qu'il ne s'applique pas à un ROI. Le ROI n'est
  //  pas une proportion : c'est un rapport de montants, possiblement très
  //  asymétrique (beaucoup de −1 €, quelques gros dividendes). D'où le
  //  bootstrap par quantiles empiriques, déjà retenu par PC-11.
  // ════════════════════════════════════════════════════════════════════════════

  /// Intervalle de confiance bootstrap du ROI officiel d'un ensemble de paris.
  ///
  /// `numerateurs[i]` = `resultatNet` du pari i, `denominateurs[i]` = SA mise.
  /// L'appariement est structurel : les deux listes sont construites dans la
  /// même boucle, dans le même ordre.
  ///
  /// La `moyenne` de l'intervalle rendu est le RAPPORT (0,90 = +90 %), pas un
  /// pourcentage : le facteur 100 reste l'affichage.
  IntervalleConfiance intervalleRoiOfficielDepuis(
      List<ResultatFinancierSimule> paris) {
    final numerateurs = <double>[];
    final denominateurs = <double>[];
    for (final p in paris) {
      if (!p.estDetermine) continue; // hors mises, hors ROI
      final net = p.resultatNet;
      if (net == null || p.mise <= 0.0) continue;
      numerateurs.add(net);
      denominateurs.add(p.mise);
    }
    return intervalleConfianceRapportDeSommes(
      numerateurs: numerateurs,
      denominateurs: denominateurs,
    );
  }

  /// Intervalle de confiance bootstrap du ROI officiel du périmètre filtré.
  IntervalleConfiance intervalleRoiOfficiel(RoiValueFilters filters) =>
      intervalleRoiOfficielDepuis(parisOfficiels(filters));

  List<RoiOfficielParGroupe> bilanOfficielParDiscipline(RoiValueFilters base) =>
      [
        for (final d in const ['Plat', 'Trot', 'Obstacle'])
          RoiOfficielParGroupe(
            label: d,
            bilan: bilanOfficiel(base.copyWith(discipline: d)),
          ),
      ];

  /// Bilan officiel PAR TYPE DE PARI, avec l'intervalle de confiance du ROI.
  ///
  /// Le bilan est construit sur les MÊMES paris que l'intervalle : une seule
  /// liste, donc aucune divergence possible entre le ROI affiché et la
  /// grandeur dont on donne les bornes.
  List<RoiOfficielParGroupe> bilanOfficielParTypePari(RoiValueFilters base) => [
        for (final t in kTypesPariRoi)
          _groupeAvecIntervalleRoi(
              t, base.copyWith(typePari: t, discipline: 'Toutes')),
      ];

  RoiOfficielParGroupe _groupeAvecIntervalleRoi(
      String label, RoiValueFilters filters) {
    final paris = parisOfficiels(filters);
    return RoiOfficielParGroupe(
      label: label,
      bilan: BilanFinancierSimule.depuis(paris),
      intervalleRoi: intervalleRoiOfficielDepuis(paris),
    );
  }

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

  // ════════════════════════════════════════════════════════════════════════════
  //  ROI GLOBAL
  // ════════════════════════════════════════════════════════════════════════════

  RoiSummary calculerResume(RoiValueFilters filters) {
    final pronos = _filtrer(filters);

    int    nbParisRoi = 0;
    int    gagnants   = 0;
    int    perdants   = 0;
    int    outsiders  = 0;
    double mises      = 0;
    double retours    = 0;
    double sommeCoteG = 0;
    int    nbCotesG   = 0; // gagnants dont le dividende est connu
    // ★ PC-10 (BL2-A12) : base du ROI = paris chiffrables sur cote seulement.
    int    nbChiffrables    = 0;
    double misesChiffrables = 0;

    // ★ A4-4 : nombre de pronostics retenus PAR LE FILTRE et porteurs d'un
    // pari conseillé. C'est exactement la valeur que `nbCourses` avait avant
    // le déplacement du filtre : les abstentions ne comptent pas comme une
    // course pariée. Aucune formule de rentabilité n'est touchée.
    int    nbCoursesPariees = 0;

    for (final p in pronos) {
      // ── ★ A4-4 : exclusion des ABSTENTIONS du ROI FINANCIER ───────────────
      // « À surveiller » ne désigne pas un pari conseillé : l'IA y recommande
      // explicitement de ne pas parier. L'inclure reviendrait à compter une
      // abstention comme une mise, donc à gonfler mises, gagnants, taux de
      // réussite et ROI — alors qu'aucun euro n'a été engagé.
      //
      // Ce garde-fou est placé ICI et non dans `_filtrer` : `calculerResume`
      // est la SEULE méthode du service qui engage une mise virtuelle de 1 €.
      // Les analyses non financières (Value, Outsiders, Faux favoris) doivent
      // au contraire pouvoir voir les abstentions — c'est l'objet de cet
      // ajustement de portée.
      //
      // Les formules de rentabilité ci-dessous restent STRICTEMENT inchangées.
      if ((p.typePariConseille ?? '') == 'À surveiller') continue;
      nbCoursesPariees++;

      // ★ PC-10 (second temps) — EFFECTIF CORRIGÉ.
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

    final gainNet = retours - misesChiffrables;
    final roi     = misesChiffrables == 0
        ? 0.0
        : (gainNet / misesChiffrables) * 100.0;

    return RoiSummary(
      nbCourses:            nbCoursesPariees,
      nbParisRoi:           nbParisRoi,
      mises:                mises,
      nbParisChiffrables:   nbChiffrables,
      misesChiffrables:     misesChiffrables,
      retours:              retours,
      gainNet:              gainNet,
      roi:                  roi,
      gagnants:             gagnants,
      perdants:             perdants,
      tauxReussite:         nbParisRoi == 0 ? 0.0 : gagnants / nbParisRoi * 100.0,
      outsidersGagnants:    outsiders,
      coteMoyenneGagnants:  nbCotesG == 0 ? 0.0 : sommeCoteG / nbCotesG,
    );
  }

  // ════════════════════════════════════════════════════════════════════════════
  //  ROI PAR DISCIPLINE
  // ════════════════════════════════════════════════════════════════════════════

  List<RoiByGroup> roiParDiscipline(RoiValueFilters base) {
    return ['Plat', 'Trot', 'Obstacle'].map((d) => RoiByGroup(
      label:   d,
      summary: calculerResume(base.copyWith(discipline: d)),
    )).toList();
  }

  // ════════════════════════════════════════════════════════════════════════════
  //  ROI PAR TYPE DE PARI
  // ════════════════════════════════════════════════════════════════════════════

  List<RoiByGroup> roiParTypePari(RoiValueFilters base) {
    return kTypesPariRoi.map((t) => RoiByGroup(
      label:   t,
      summary: calculerResume(base.copyWith(typePari: t, discipline: 'Toutes')),
    )).toList();
  }

  // ════════════════════════════════════════════════════════════════════════════
  //  ★ ARB-A4 — OPPORTUNITÉS « DIVERGENCE », ET NON « VALEUR ».
  //
  //  MESURE QUI JUSTIFIE CE RENOMMAGE (option (b) de l'arbitrage ARB-A4,
  //  `20_variantes_criteres.log`, 787 courses d'épreuve, 1 € Simple Gagnant) :
  //
  //  | Sélection                    | Paris | Gagnants | ROI [IC 95 %]           |
  //  |------------------------------|-------|----------|-------------------------|
  //  | Tous les partants            | 9 541 | 8,3 %    | −25,0 % [−31,0 ; −19,0] |
  //  | Divergence ≥ 60 (cette règle)| 5 333 | 11,5 %   | −9,5 %  [−15,8 ; −2,6]  |
  //  | Divergence ≥ 80              | 4 115 | 12,6 %   | −12,0 % [−19,0 ; −3,9]  |
  //
  //  ⚠️ AUCUNE sélection n'est GAGNANTE. Divergence ≥ 60 perd moins que la
  //  moyenne parce qu'elle ÉVITE les gros outsiders — c'est l'effet de la
  //  tranche de cotes 2,5–15, pas un signe de valeur. Le critère de divergence
  //  est mesuré comme une SECONDE note de cote (corrélation 0,683 avec
  //  −ln(cote)), avec 33,7 % des partants au plafond.
  //
  //  Le CALCUL et la SÉLECTION sont INCHANGÉS : seule l'INTERPRÉTATION
  //  change. « Le nom doit suivre la mesure, pas l'inverse. »
  // ════════════════════════════════════════════════════════════════════════════

  List<ValueOpportunity> detecterValue(RoiValueFilters filters) {
    final pronos = _filtrer(filters);
    final out    = <ValueOpportunity>[];

    for (final p in pronos) {
      final cote = _coteFavori(p);
      if (cote == null || cote < 5.0) continue;

      final scoreIa    = _scoreIaFavori(p);
      final divergence = _divergenceFavori(p);

      // Score IA fort + cote intéressante + divergence positive (IA > marché)
      if (scoreIa < 70.0 || divergence < 60.0) continue;

      final favori = p.favoriIA ?? '-';
      final gagne  = _estBon(p);

      out.add(ValueOpportunity(
        date:        _dateLabel(p),
        discipline:  p.discipline,
        courseKey:   p.courseKey,
        courseNom:   p.nomCourse,
        typePari:    p.typePariConseille ?? 'Inconnu',
        favoriIa:    favori,
        scoreIa:     scoreIa,
        cote:        cote,
        divergence:  divergence,
        gagne:       gagne,
        // ★ PC-10 : pas de « retour » en euros hors Simple Gagnant.
        retour:      !estTypeChiffrableSurCote(p.typePariConseille)
            ? null
            : (gagne ? cote : 0.0),
        // ★ ARB-A4 : ne plus écrire « Value … validée ». « Validée » laissait
        //   entendre un avantage démontré, or le ROI de cette règle est
        //   NÉGATIF (−9,5 %). On nomme ce qui est mesuré : un ÉCART entre l'IA
        //   et le marché, et son issue observée.
        explication: gagne
            ? 'Divergence favorable, confirmée par le résultat '
                '(${scoreIa.toStringAsFixed(0)} pts, cote ${cote.toStringAsFixed(1)})'
            : 'Divergence favorable, NON confirmée par le résultat '
                '(cote ${cote.toStringAsFixed(1)}) — le marché avait raison',
      ));
    }

    out.sort((a, b) => b.divergence.compareTo(a.divergence));
    return out.take(50).toList();
  }

  // ════════════════════════════════════════════════════════════════════════════
  //  OUTSIDERS GAGNANTS
  //  Chevaux avec cotesPmuParNumero >= 8.0 arrivés dans le top 3 réel
  // ════════════════════════════════════════════════════════════════════════════

  List<OutsiderAnalyse> analyserOutsiders(RoiValueFilters filters) {
    final pronos = _filtrer(filters);
    final out    = <OutsiderAnalyse>[];

    for (final p in pronos) {
      final arrivee = p.arriveeReelle;
      if (arrivee == null || arrivee.isEmpty) continue;

      // Chercher dans cotesPmuParNumero les chevaux cote >= 8
      for (final entry in p.cotesPmuParNumero.entries) {
        final numero = entry.key;
        final cote   = entry.value;
        if (cote < 8.0) continue;

        final numeroInt = int.tryParse(numero);
        if (numeroInt == null) continue;

        // A-t-il fini dans le top 3 réel ?
        final rangReel = arrivee.indexOf(numeroInt) + 1;
        if (rangReel <= 0 || rangReel > 3) continue;

        // Quel était son rang IA ?
        final topIA   = p.topNIA;
        final rangIa  = topIA.indexOf(numero) + 1; // 0 si absent → +1 = 0 non trouvé
        final detecte = rangIa > 0 && rangIa <= 5;

        out.add(OutsiderAnalyse(
          date:        _dateLabel(p),
          discipline:  p.discipline,
          courseKey:   p.courseKey,
          courseNom:   p.nomCourse,
          numero:      numero,
          cote:        cote,
          rangIa:      rangIa, // 0 = absent du classement IA
          rangReel:    rangReel,
          detecteParIa: detecte,
          commentaire: detecte
              ? 'Outsider détecté par l\'IA (rang IA : $rangIa)'
              : rangIa == 0
                  ? 'Outsider non classé par l\'IA — raté'
                  : 'Outsider mal classé par l\'IA (rang IA : $rangIa)',
        ));
      }
    }

    out.sort((a, b) => b.cote.compareTo(a.cote));
    return out.take(50).toList();
  }

  // ════════════════════════════════════════════════════════════════════════════
  //  FAUX FAVORIS IA
  //  confiancePredite >= 80 ET pari perdant
  // ════════════════════════════════════════════════════════════════════════════

  List<FauxFavoriIa> detecterFauxFavoris(RoiValueFilters filters) {
    final pronos = _filtrer(filters);
    final out    = <FauxFavoriIa>[];

    for (final p in pronos) {
      final confiance = p.confiancePredite;
      if (confiance == null || confiance < 80.0) continue;

      final gagne = _estBon(p);
      if (gagne) continue; // seulement les perdants

      final favori = p.favoriIA ?? '-';
      final cote   = _coteFavori(p) ?? 0.0;

      out.add(FauxFavoriIa(
        date:            _dateLabel(p),
        discipline:      p.discipline,
        courseKey:       p.courseKey,
        courseNom:       p.nomCourse,
        typePari:        p.typePariConseille ?? 'Inconnu',
        favoriIa:        favori,
        confianceIa:     confiance,
        cote:            cote,
        raisonProbable:  _raisonFauxFavori(p, confiance),
      ));
    }

    out.sort((a, b) => b.confianceIa.compareTo(a.confianceIa));
    return out.take(50).toList();
  }

  String _raisonFauxFavori(IaPronostic p, double confiance) {
    final div = _divergenceFavori(p);
    final cote = _coteFavori(p);

    if (div < 40.0) return 'Faible divergence — pari défavorable au marché';
    if (cote != null && cote < 2.5) return 'Trop favori du marché — cote insuffisante';
    if (confiance >= 90.0) return 'Sur-confiance IA — signal d\'alarme';
    return 'Confiance élevée mais résultat non confirmé';
  }

  // ════════════════════════════════════════════════════════════════════════════
  //  STATS RAPIDES — utilisées par le bandeau résumé
  // ════════════════════════════════════════════════════════════════════════════

  /// Nb total de pronostics avec résultat disponibles (sans filtre).
  int get nbPronosticsTotal =>
      IaMemoryService.instance.pronosticsAvecResultat.length;
}
