// ══════════════════════════════════════════════════════════════════════════════
//  roi_value_models.dart — Modèles de données ROI / Value Analytics
//  ★ v10.46 — Module 100% lecture seule
//  Source : IaPronostic (champs réels vérifiés)
// ══════════════════════════════════════════════════════════════════════════════

// ─── Filtres globaux ──────────────────────────────────────────────────────────

class RoiValueFilters {
  final String discipline; // 'Toutes' | 'Plat' | 'Trot' | 'Obstacle'

  /// ★ PC-15 / BL2-A22 — PÉRIODES ADMISES, alignées sur le mécanisme commun
  ///   (`lib/utils/date_utils.dart` + `ia_calendrier_tab.dart`) :
  ///     • 'aujourdhui' : la journée en cours, EN TEMPS RÉEL ;
  ///     • '7j'   : les 6 jours précédents ET aujourd'hui (7 jours inclus) ;
  ///     • '30j'  : les 29 jours précédents ET aujourd'hui (30 jours inclus) ;
  ///     • 'perso' : période personnalisée INCLUSIVE (bornes [debut, fin]) ;
  ///     • 'complet': totalité des données admissibles disponibles.
  ///   AVANT : seuls 'complet', '30j' et '7j' existaient, la borne étant
  ///   `DateTime.now().subtract(Duration(days: 7|30))` — une fenêtre GLISSANTE
  ///   À L'HEURE près, qui excluait le début du 7ᵉ jour et pouvait faire
  ///   disparaître des pronostics selon l'heure de consultation. Aucune
  ///   période « aujourd'hui » ni personnalisée n'était offerte.
  final String periode;
  final String typePari;   // 'Tous' | 'Simple Gagnant' | etc.

  /// Bornes de la période personnalisée, normalisées au jour par l'écran.
  /// Ignorées hors 'perso'.
  final DateTime? debutPerso;
  final DateTime? finPerso;

  const RoiValueFilters({
    this.discipline = 'Toutes',
    this.periode    = 'complet',
    this.typePari   = 'Tous',
    this.debutPerso,
    this.finPerso,
  });

  RoiValueFilters copyWith({
    String? discipline,
    String? periode,
    String? typePari,
    DateTime? debutPerso,
    DateTime? finPerso,
  }) => RoiValueFilters(
    discipline: discipline ?? this.discipline,
    periode:    periode    ?? this.periode,
    typePari:   typePari   ?? this.typePari,
    debutPerso: debutPerso ?? this.debutPerso,
    finPerso:   finPerso   ?? this.finPerso,
  );

  /// Vrai si les deux bornes de la période personnalisée sont connues.
  bool get persoComplete => debutPerso != null && finPerso != null;
}

// ─── Résumé ROI global ou par groupe ─────────────────────────────────────────

class RoiSummary {
  final int    nbCourses;           // nb pronostics avec résultat dans le filtre
  // ★ PC-10 : paris conseillés dont le résultat est connu, GAGNÉS OU PERDUS.
  //   (Avant : seulement ceux dont le favori avait un dividende, c.-à-d. ceux
  //   qu'il avait gagnés.) Base du taux de réussite, PAS du ROI.
  final int    nbParisRoi;
  final double mises;               // toujours = nbParisRoi × 1 €
  final double retours;             // somme des dividendes Gagnant encaissés
  final double gainNet;             // retours - mises
  final double roi;                 // gainNet / mises × 100
  final int    gagnants;            // paris validés par _estBonConseilParType
  final int    perdants;
  final double tauxReussite;        // gagnants / nbParisRoi × 100
  final int    outsidersGagnants;   // gagnants avec coteFavoriPmu >= 8.0
  final double coteMoyenneGagnants; // moyenne des cotes gagnantes

  /// ★ É10 renforcée / PC-10 (BL2-A12) — paris dont le retour peut être
  /// ESTIMÉ sur une cote : les Simple Gagnant seulement. [retours], [gainNet]
  /// et [roi] ne portent QUE sur eux. [mises] garde son sens historique (une
  /// mise virtuelle de 1 € par pari, tous types) et n'est PAS la base du ROI :
  /// la base est [misesChiffrables].
  final int    nbParisChiffrables;
  final double misesChiffrables;

  /// Faux quand aucun pari du périmètre n'est chiffrable : [roi] et [gainNet]
  /// valent alors 0 par convention et ne doivent pas être affichés.
  bool get roiChiffrable => nbParisChiffrables > 0;

  const RoiSummary({
    required this.nbCourses,
    required this.nbParisRoi,
    required this.mises,
    required this.retours,
    required this.gainNet,
    required this.roi,
    required this.gagnants,
    required this.perdants,
    required this.tauxReussite,
    required this.outsidersGagnants,
    required this.coteMoyenneGagnants,
    this.nbParisChiffrables = 0,
    this.misesChiffrables = 0,
  });

  static const RoiSummary vide = RoiSummary(
    nbCourses: 0, nbParisRoi: 0, mises: 0, retours: 0,
    gainNet: 0, roi: 0, gagnants: 0, perdants: 0,
    tauxReussite: 0, outsidersGagnants: 0, coteMoyenneGagnants: 0,
  );
}

// ─── ROI par groupe (discipline ou type de pari) ──────────────────────────────

class RoiByGroup {
  final String     label;
  final RoiSummary summary;

  const RoiByGroup({required this.label, required this.summary});
}

// ─── Value Opportunity ────────────────────────────────────────────────────────
// IA optimiste vs marché : score IA élevé + cote >= 5 + divergence forme/cote

class ValueOpportunity {
  final String   date;         // datePronostic formatée
  final String   discipline;
  final String   courseKey;
  final String   courseNom;    // nomCourse
  final String   typePari;     // typePariConseille
  final String   favoriIa;     // numéro du favori IA (topNIA[0])
  final double   scoreIa;      // score du favori IA (scoresIA[favoriIa])
  final double   cote;         // coteFavoriPmu ou cotesPmuParNumero[favoriIa]
  final double   divergence;   // scoresCriteres[favoriIa].divergence (0-100)
  final bool     gagne;        // estBonConseil
  final double?  retour;       // ★ PC-10 : cote si gagné, 0 sinon ; null si le type n'est pas chiffrable sur cote
  final String   explication;

  const ValueOpportunity({
    required this.date,
    required this.discipline,
    required this.courseKey,
    required this.courseNom,
    required this.typePari,
    required this.favoriIa,
    required this.scoreIa,
    required this.cote,
    required this.divergence,
    required this.gagne,
    required this.retour,
    required this.explication,
  });
}

// ─── Faux favori IA ───────────────────────────────────────────────────────────
// confiancePredite >= 80 mais pari perdant

class FauxFavoriIa {
  final String   date;
  final String   discipline;
  final String   courseKey;
  final String   courseNom;
  final String   typePari;
  final String   favoriIa;      // numéro String (topNIA[0])
  final double   confianceIa;   // confiancePredite
  final double   cote;          // coteFavoriPmu si dispo, 0 sinon
  final String   raisonProbable;

  const FauxFavoriIa({
    required this.date,
    required this.discipline,
    required this.courseKey,
    required this.courseNom,
    required this.typePari,
    required this.favoriIa,
    required this.confianceIa,
    required this.cote,
    required this.raisonProbable,
  });
}

// ─── Outsider analysé ─────────────────────────────────────────────────────────
// Cheval avec cote >= 8 qui arrive dans le top 3 réel

class OutsiderAnalyse {
  final String date;
  final String discipline;
  final String courseKey;
  final String courseNom;
  final String numero;      // String pour cohérence avec cotesPmuParNumero
  final double cote;
  final int    rangIa;      // position dans topNIA (1-based), 0 si absent
  final int    rangReel;    // position dans arriveeReelle (1-based)
  final bool   detecteParIa; // rangIa > 0 && rangIa <= 5
  final String commentaire;

  const OutsiderAnalyse({
    required this.date,
    required this.discipline,
    required this.courseKey,
    required this.courseNom,
    required this.numero,
    required this.cote,
    required this.rangIa,
    required this.rangReel,
    required this.detecteParIa,
    required this.commentaire,
  });
}

// ─── ★ É10 renforcée / PC-10 (BL2-A12) — ce qui est chiffrable sur une cote ──
//
// AVANT : `retours += cote du favori` pour TOUS les types de pari. Un Simple
// Placé, un Couplé, un Tiercé gagnés étaient crédités de la cote GAGNANT du
// favori, qui n'a aucun rapport avec leur dividende. Le ROI et le gain net
// affichés hors Simple Gagnant n'avaient pas de sens financier.
//
// APRÈS : seul le Simple Gagnant est chiffré, et il l'est comme une
// ESTIMATION (la cote lue avant la course n'est pas le rapport définitif).
// Les autres types gardent leur décompte gagnés / perdus et leur taux de
// réussite ; leur montant est déclaré « non chiffrable ».
//
// Les autres types sont chiffrés par le bilan aux rapports officiels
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

/// Vrai si le retour d'un pari de ce type peut être estimé par la cote du
/// cheval joué.
bool estTypeChiffrableSurCote(String? typePari) => typePari == 'Simple Gagnant';

String libelleRoiEstime(RoiSummary s) => s.roiChiffrable
    ? '${s.roi >= 0 ? '+' : ''}${s.roi.toStringAsFixed(1)}%'
    : 'non chiffrable';

String libelleGainNetEstime(RoiSummary s) => s.roiChiffrable
    ? '${s.gainNet >= 0 ? '+' : ''}${s.gainNet.toStringAsFixed(2)} €'
    : 'non chiffrable';

const String kMentionRoiEstime =
    "ROI Simple Gagnant au dividende conservé : 1 € sur le favori IA, retour = "
    "dividende Gagnant relevé après la course et conservé avec le pronostic ; "
    "un pari perdu compte pour sa mise. Seules les courses dont ce dividende a "
    "été relevé sont chiffrées. Les autres types de pari ne sont pas chiffrés "
    "ici : voir le ROI aux rapports officiels.";
