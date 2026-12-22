// ═══════════════════════════════════════════════════════════════════════════
//  §10 — LES SEPT SEUILS DÉCISIONNELS PROBABILISTES (D4 DE FABLE)
//
//  ── CE QUE CE FICHIER APPORTE, ET CE QU'IL NE TOUCHE PAS ──────────────────
//
//  Le §10 exige de « remplacer l'utilisation du score affiché comme grandeur
//  décisionnelle probabiliste par les probabilités correctement calibrées »,
//  avec les seuils EXACTS de D4 et sans inventer de valeur.
//
//  Ce module porte donc :
//    · les sept seuils D4, en CONSTANTES NOMMÉES et DATÉES ;
//    · la traduction « probabilité calibrée → décision », seuil par seuil ;
//    · la table de calibration d'où sortent ces probabilités, avec la
//      possibilité de lui substituer l'objet daté du §8.4.
//
//  Ce module NE fait PAS :
//    · il ne modifie NI `SeuilsConfianceAdaptatifs`, NI `cascadeRecommandation`,
//      NI aucun seuil existant : la bascule décisionnelle est un ACTE
//      D'EXPLOITATION qui se décide séparément (`kSeuilsD4Actifs`) ;
//    · il ne recalcule aucun score, aucun poids, aucun pronostic ;
//    · il n'écrit rien et ne lit aucune horloge.
//
//  ── POURQUOI UN DRAPEAU, ET POURQUOI SON DÉFAUT EST `false` ───────────────
//
//  Le §10 dit lui-même « sans effet décisionnel validé » pour le Quarté et
//  « dans le cadre du déploiement autorisé » pour le remplacement des anciennes
//  variables. Tant que la validation prospective du corpus n'a pas eu lieu, la
//  cascade historique reste la référence : la remplacer d'office changerait
//  TOUS les paris conseillés sans mesure à l'appui. Le module est donc
//  entièrement CALCULÉ et TESTÉ, et son branchement est un seul booléen,
//  documenté, réversible, et vérifié par test.
// ═══════════════════════════════════════════════════════════════════════════

import 'recalibration_dynamique.dart';

// ───────────────────────────────────────────────────────────────────────────
//  1. LES SEPT SEUILS DE D4, VERBATIM
//
//  ⚠️ CHAQUE VALEUR EST RECOPIÉE DE LA CONSIGNE (§10, tableau D4). Aucune
//     n'est arrondie, aucune n'est déduite d'une autre, aucune n'est ajoutée.
//     Les noms portent l'unité (« trentePourCent ») pour qu'aucun lecteur ne
//     puisse confondre une probabilité (0–1) avec un pourcentage (0–100).
// ───────────────────────────────────────────────────────────────────────────

/// `Simple Gagnant | P_SG ≥ 30 % et cote ≤ 8`.
const double kD4SimpleGagnantProba = 0.30;

/// `Simple Gagnant | ... cote ≤ 8` — limite de cote CONSERVÉE telle quelle.
const double kD4CoteSimpleGagnantMax = 8.0;

/// `Gagnant+Placé | P_SG ≥ 30 % et cote > 8`.
const double kD4GagnantPlaceProbaGagnant = 0.30;

/// `Gagnant+Placé | ... sinon P_SP ≥ 35 %`.
const double kD4GagnantPlaceProbaPlace = 0.35;

/// `Simple Placé | P_SP ≥ 50 %`.
const double kD4SimplePlaceProba = 0.50;

/// `Couplé Gagnant | P_CG ≥ 35 %`.
const double kD4CoupleGagnantProba = 0.35;

/// `Couplé Placé | P_CP ≥ 45 %`.
const double kD4CouplePlaceProba = 0.45;

/// `Tiercé | P_T3 ≥ 40 %`.
const double kD4TierceProba = 0.40;

/// `Quarté | Conserver son état sans effet décisionnel validé`.
///
/// ⚠️ D4 NE FIXE AUCUNE VALEUR POUR LE QUARTÉ. On n'en invente donc pas : le
///    Quarté garde son état historique, et la décision probabiliste est
///    DÉCLARÉE INDISPONIBLE (`null`) plutôt que fabriquée. Rendre 0,0 ou 1,0
///    reviendrait à trancher une question que la consigne laisse ouverte.
const double? kD4QuarteProba = null;

/// Le Quarté a-t-il un effet décisionnel validé par D4 ?
const bool kD4QuarteAEffetDecisionnel = false;

// ───────────────────────────────────────────────────────────────────────────
//  2. BASCULE DE DÉPLOIEMENT
// ───────────────────────────────────────────────────────────────────────────

/// ★ INTERRUPTEUR DE DÉPLOIEMENT DES SEPT SEUILS D4.
///
/// ★★ CONSIGNE H — CE DRAPEAU EST DÉSORMAIS `true`, ET C'EST MESURÉ. ★★
///
/// État précédent : `false`, au motif que la condition d'activation — « ce
/// basculement doit être accompagné d'une validation prospective sur corpus
/// réel » — n'était pas satisfaite.
///
/// Ce motif reposait sur DEUX erreurs, toutes deux corrigées :
///
///   ① UNE AFFIRMATION FAUSSE SUR LES DONNÉES. « Le corpus ne conserve aucun
///      ordre d'arrivée » était vrai de `jeu.json` et FAUX du corpus complet :
///      `recherche_math/corpus/arrivees.json` porte `ordreArrivee` complet.
///      Mesuré : jointure 2 534/2 534, ordre ≥ 2 sur 2 534, ordre ≥ 3 sur
///      2 533. Couplé Gagnant et Tiercé sont donc MESURABLES, et mesurés.
///
///   ② UNE EXIGENCE QUI N'ÉTAIT PAS ÉCRITE. Le rendement de la sélection
///      (78,8 % à 98,8 %) avait été érigé en condition de blocage. La phrase
///      de la consigne ne le mentionne pas. Il est désormais PUBLIÉ comme
///      observation d'exploitation, sans effet bloquant.
///
/// Le journal historique valid_d4_ordre.log n'établit pas à lui seul la
/// calibration. Il confond victoire et placement, et évalue le Couplé
/// Placé à une profondeur incorrecte. Voir validation_d4_appariee.py.
/// Les seuils restent ceux du dossier de décision, sans réoptimisation.
///
/// ⚠️ Ce drapeau ne désactive AUCUNE protection : il choisit laquelle de deux
///    règles EXISTANTES s'applique. Il ne supprime ni le plancher d'effectif
///    du §8.4, ni la conservation du dernier état valide, ni les abstentions
///    sur donnée manquante, ni la règle d'éligibilité PMU (ARB-57.3).
const bool kSeuilsD4Actifs = true;

// ───────────────────────────────────────────────────────────────────────────
//  3. LA TABLE DE CALIBRATION UTILISÉE
// ───────────────────────────────────────────────────────────────────────────

/// La calibration qui produit les probabilités décisionnelles.
///
/// ⚠️ PAR DÉFAUT, CE SONT LES PARAMÈTRES LIVRÉS (`kParametresInitiaux`) : β =
///    0,0871, γ = 1,018, et les sept recalages Platt dont les trois recalculés
///    exactement au §8.2. C'est ce que le §8.4 exige — « les paramètres
///    initiaux de Fable doivent rester ceux livrés au démarrage ».
///
/// Une calibration RÉESTIMÉE n'est utilisée que si l'appelant la fournit
/// explicitement (objet daté du §8.4, restauré par `MagasinCalibration`). Dans
/// ce cas, elle porte son propre écart et sa propre date : elle ne peut pas
/// être confondue avec la calibration livrée.
class TableCalibrationDecisionnelle {
  const TableCalibrationDecisionnelle({
    required this.parametres,
    this.origine = kOrigineCalibrationInitiale,
    this.dateMesure,
    this.dateRupture,
    this.nbCoursesAjustement,
    this.gammaReestime,
    this.gammaCourses,
    this.declencheurArme = false,
  });

  /// Les paramètres effectivement appliqués.
  final ParametresCalibration parametres;

  /// `initiale_fable` ou `reestimee` — jamais un troisième état inventé.
  final String origine;

  final DateTime? dateMesure;
  final DateTime? dateRupture;
  final int? nbCoursesAjustement;
  // null signifie que la provenance n'était pas transmise par la table.
  final bool? gammaReestime;
  final int? gammaCourses;

  /// L'écart prévu/observé du premier dépasse-t-il deux erreurs-types ?
  final bool declencheurArme;

  bool get estReestimee => origine == kOrigineCalibrationReestimee;

  /// La table livrée : celle du démarrage, jamais modifiée en place.
  static TableCalibrationDecisionnelle livree() =>
      TableCalibrationDecisionnelle(parametres: kParametresInitiaux);

  /// Sérialise la table ENTIÈRE : ses paramètres §8.4 et sa provenance.
  ///
  /// ★ §2 de l'arbitrage — « Le calcul doit rester pur et utiliser
  ///   exclusivement les données, pondérations et paramètres de calibration
  ///   correspondant à l'instant de décision. »
  ///
  /// Un consommateur qui décide dans un ISOLATE (c'est le cas de
  /// `data_refresh_service`, où `IaMemoryService.instance` est une instance
  /// neuve) ne peut pas lire la table depuis le magasin : l'état y serait
  /// absent. Il doit donc la TRANSPORTER. Ce couple
  /// [versJson] / [depuisJsonComplet] est le seul moyen de le faire SANS
  /// déplacer la décision hors de l'instant de décision : c'est la table
  /// capturée par le processus principal, à SON instant, qui traverse.
  ///
  /// ⚠️ Aucune valeur n'est créée : `dateMesure` et `dateRupture` absentes
  ///    restent `null`, et `nbCoursesAjustement` absent reste `null`.
  Map<String, dynamic> versJson() => <String, dynamic>{
        'parametres': parametres.toJson(),
        'origine': origine,
        'dateMesure': dateMesure?.toIso8601String(),
        'dateRupture': dateRupture?.toIso8601String(),
        'nbCoursesAjustement': nbCoursesAjustement,
        if (gammaReestime != null) 'gammaReestime': gammaReestime,
        if (gammaCourses != null) 'gammaCourses': gammaCourses,
        'declencheurArme': declencheurArme,
      };

  /// Reconstitue une table depuis [json]. Rend `null` si le contenu ne permet
  /// pas de la reconstruire INTÉGRALEMENT.
  ///
  /// ⚠️ On ne reconstitue JAMAIS une calibration partielle : une table dont
  ///    l'origine ou les paramètres manquent déciderait avec des valeurs qui
  ///    ne sont pas les siennes. Dans ce cas l'appelant retombe sur le
  ///    mécanisme existant (table livrée, ou table restaurée du magasin) —
  ///    il n'invente rien.
  static TableCalibrationDecisionnelle? depuisJsonComplet(Object? json) {
    if (json is! Map) return null;
    final ParametresCalibration? p = ParametresCalibration.depuisJson(json['parametres']);
    if (p == null || !p.estCoherent) return null;
    final Object? o = json['origine'];
    if (o is! String || o.isEmpty) return null;
    return TableCalibrationDecisionnelle(
      parametres: p,
      origine: o,
      dateMesure: _dateDepuisJson(json['dateMesure']),
      dateRupture: _dateDepuisJson(json['dateRupture']),
      nbCoursesAjustement:
          json['nbCoursesAjustement'] is int ? json['nbCoursesAjustement'] as int : null,
      gammaReestime: json['gammaReestime'] is bool ? json['gammaReestime'] as bool : null,
      gammaCourses: json['gammaCourses'] is int ? json['gammaCourses'] as int : null,
      declencheurArme: json['declencheurArme'] == true,
    );
  }

  static DateTime? _dateDepuisJson(Object? v) =>
      v is String ? DateTime.tryParse(v) : null;

  /// Construit une table depuis un objet daté du §8.4.
  ///
  /// ⚠️ Un objet dont les paramètres ne sont PAS cohérents est REFUSÉ : on ne
  ///    remplace pas une calibration valide par une calibration douteuse. Le
  ///    dernier état valide reste en place, conformément au §8.4.
  static TableCalibrationDecisionnelle? depuisObjet(
      ObjetCalibrationDate objet) {
    if (!objet.parametres.estCoherent) return null;
    return TableCalibrationDecisionnelle(
      parametres: objet.parametres,
      origine: objet.origine,
      dateMesure: objet.dateMesure,
      dateRupture: objet.dateRupture,
      nbCoursesAjustement: objet.nbCoursesAjustement,
      gammaReestime: objet.gammaReestime,
      gammaCourses: objet.gammaCourses,
      declencheurArme: objet.declencheurArme,
    );
  }

  @override
  String toString() => 'TableCalibrationDecisionnelle($origine, '
      'β=${parametres.beta}, γ=${parametres.gamma}, '
      'déclencheur=${declencheurArme ? "ARMÉ" : "au repos"})';
}

// ───────────────────────────────────────────────────────────────────────────
//  4. LA DÉCISION, SEUIL PAR SEUIL
// ───────────────────────────────────────────────────────────────────────────

/// Verdict d'un seuil : la règle est-elle satisfaite, et POURQUOI.
///
/// ⚠️ Un verdict porte TOUJOURS un motif lisible. Un booléen nu obligerait
///    chaque écran à réinventer la justification, donc à diverger.
class VerdictSeuilD4 {
  const VerdictSeuilD4({
    required this.typePari,
    required this.satisfait,
    required this.motif,
    this.probabiliteGagnant,
    this.probabilitePlace,
    this.cote,
    this.seuilApplique,
    this.probabiliteBranche,
  });

  final String typePari;
  final bool satisfait;
  final String motif;

  /// P_SG quand elle a servi à décider.
  final double? probabiliteGagnant;

  /// P_SP quand elle a servi à décider.
  final double? probabilitePlace;

  /// Cote réellement connue, ou `null`.
  final double? cote;

  /// Le seuil effectivement comparé, ou `null` si la règle n'en a pas.
  final double? seuilApplique;

  /// En Gagnant+Placé les deux probabilités sont conservées. Seule la
  /// branche qui a tranché sait quelle valeur expliquer avec le seuil.
  final double? probabiliteBranche;

  bool get abstention => !satisfait;

  @override
  String toString() => 'VerdictSeuilD4($typePari, '
      '${satisfait ? "satisfait" : "abstention"}, $motif)';
}

/// Applique la règle D4 du **Simple Gagnant**.
///
/// Règle : `P_SG ≥ 30 % ET cote ≤ 8`.
///
/// ⚠️ COTE INCONNUE ⇒ PAS DE SIMPLE GAGNANT. C'est une décision explicite de
///    D4 (« absence de SG ou G+P lorsque la cote nécessaire est inconnue »).
///    Un `0.0` de cote n'est PAS une cote courte : c'est une absence.
VerdictSeuilD4 verdictSimpleGagnantD4({
  required double probabiliteGagnant,
  double? cote,
}) {
  if (cote == null || !cote.isFinite || cote <= 0.0 || cote >= 99.0) {
    return VerdictSeuilD4(
      typePari: 'Simple Gagnant',
      satisfait: false,
      motif: 'Cote inconnue : D4 interdit un Simple Gagnant sans cote',
      probabiliteGagnant: probabiliteGagnant,
    );
  }
  if (probabiliteGagnant < kD4SimpleGagnantProba) {
    return VerdictSeuilD4(
      typePari: 'Simple Gagnant',
      satisfait: false,
      motif: 'P_SG ${_p(probabiliteGagnant)} < '
          '${_p(kD4SimpleGagnantProba)} exigé par D4',
      probabiliteGagnant: probabiliteGagnant,
      cote: cote,
      seuilApplique: kD4SimpleGagnantProba,
    );
  }
  if (cote > kD4CoteSimpleGagnantMax) {
    return VerdictSeuilD4(
      typePari: 'Simple Gagnant',
      satisfait: false,
      motif: 'Cote ${cote.toStringAsFixed(2)} > '
          '${kD4CoteSimpleGagnantMax.toStringAsFixed(1)} : le Gagnant+Placé '
          'prend le relais (règle D4)',
      probabiliteGagnant: probabiliteGagnant,
      cote: cote,
      seuilApplique: kD4CoteSimpleGagnantMax,
    );
  }
  return VerdictSeuilD4(
    typePari: 'Simple Gagnant',
    satisfait: true,
    motif: 'P_SG ${_p(probabiliteGagnant)} ≥ ${_p(kD4SimpleGagnantProba)} et '
        'cote ${cote.toStringAsFixed(2)} ≤ '
        '${kD4CoteSimpleGagnantMax.toStringAsFixed(1)}',
    probabiliteGagnant: probabiliteGagnant,
    cote: cote,
    seuilApplique: kD4SimpleGagnantProba,
  );
}

/// Applique la règle D4 du **Gagnant+Placé**.
///
/// Règle : `P_SG ≥ 30 % ET cote > 8` ; SINON `P_SP ≥ 35 %`.
///
/// ⚠️ La seconde branche est un « sinon », pas une conjonction : c'est la
///    cascade prévue par D4. La confondre avec un « et » changerait le sens de
///    la règle.
VerdictSeuilD4 verdictGagnantPlaceD4({
  required double probabiliteGagnant,
  required double probabilitePlace,
  double? cote,
}) {
  final bool coteConnue =
      cote != null && cote.isFinite && cote > 0.0 && cote < 99.0;
  // ① P_SG ≥ 30 % ET cote > 8 (cote longue : le Placé sécurise la mise).
  if (coteConnue &&
      probabiliteGagnant >= kD4GagnantPlaceProbaGagnant &&
      cote > kD4CoteSimpleGagnantMax) {
    return VerdictSeuilD4(
      typePari: 'Gagnant+Placé',
      satisfait: true,
      motif: 'P_SG ${_p(probabiliteGagnant)} ≥ '
          '${_p(kD4GagnantPlaceProbaGagnant)} et cote '
          '${cote.toStringAsFixed(2)} > '
          '${kD4CoteSimpleGagnantMax.toStringAsFixed(1)} : Gagnant+Placé',
      probabiliteGagnant: probabiliteGagnant,
      probabilitePlace: probabilitePlace,
      cote: cote,
      seuilApplique: kD4GagnantPlaceProbaGagnant,
      probabiliteBranche: probabiliteGagnant,
    );
  }
  // ② SINON P_SP ≥ 35 %.
  if (probabilitePlace >= kD4GagnantPlaceProbaPlace) {
    return VerdictSeuilD4(
      typePari: 'Gagnant+Placé',
      satisfait: true,
      motif: 'Branche « sinon » de D4 : P_SP ${_p(probabilitePlace)} ≥ '
          '${_p(kD4GagnantPlaceProbaPlace)}',
      probabiliteGagnant: probabiliteGagnant,
      probabilitePlace: probabilitePlace,
      cote: coteConnue ? cote : null,
      seuilApplique: kD4GagnantPlaceProbaPlace,
      probabiliteBranche: probabilitePlace,
    );
  }
  return VerdictSeuilD4(
    typePari: 'Gagnant+Placé',
    satisfait: false,
    motif: 'Ni P_SG ≥ ${_p(kD4GagnantPlaceProbaGagnant)} avec cote > '
        '${kD4CoteSimpleGagnantMax.toStringAsFixed(1)}, ni P_SP ≥ '
        '${_p(kD4GagnantPlaceProbaPlace)}',
    probabiliteGagnant: probabiliteGagnant,
    probabilitePlace: probabilitePlace,
    cote: coteConnue ? cote : null,
    seuilApplique: kD4GagnantPlaceProbaPlace,
    probabiliteBranche: probabilitePlace,
  );
}

/// Applique la règle D4 du **Simple Placé** : `P_SP ≥ 50 %`.
VerdictSeuilD4 verdictSimplePlaceD4({required double probabilitePlace}) {
  final bool ok = probabilitePlace >= kD4SimplePlaceProba;
  return VerdictSeuilD4(
    typePari: 'Simple Placé',
    satisfait: ok,
    motif: ok
        ? 'P_SP ${_p(probabilitePlace)} ≥ ${_p(kD4SimplePlaceProba)}'
        : 'P_SP ${_p(probabilitePlace)} < ${_p(kD4SimplePlaceProba)}',
    probabilitePlace: probabilitePlace,
    seuilApplique: kD4SimplePlaceProba,
  );
}

/// Applique la règle D4 du **Couplé Gagnant** : `P_CG ≥ 35 %`.
///
/// ⚠️ D4 REMPLACE la « garde d'équilibre des couplés » (`estEquilibre`, fondée
///    sur l'écart de score) par cette probabilité. C'est exactement ce que
///    `cascadeRecommandation` teste aujourd'hui avec `estEquilibre` : la
///    substitution est donc POSSIBLE sans réécrire la cascade, et c'est ce
///    qu'offre [equilibreProbabilisteD4].
VerdictSeuilD4 verdictCoupleGagnantD4({required double probabiliteCouple}) {
  final bool ok = probabiliteCouple >= kD4CoupleGagnantProba;
  return VerdictSeuilD4(
    typePari: 'Couplé Gagnant',
    satisfait: ok,
    motif: ok
        ? 'P_CG ${_p(probabiliteCouple)} ≥ ${_p(kD4CoupleGagnantProba)}'
        : 'P_CG ${_p(probabiliteCouple)} < ${_p(kD4CoupleGagnantProba)}',
    probabiliteGagnant: probabiliteCouple,
    seuilApplique: kD4CoupleGagnantProba,
  );
}

/// Applique la règle D4 du **Couplé Placé** : `P_CP ≥ 45 %`.
VerdictSeuilD4 verdictCouplePlaceD4({required double probabiliteCouplePlace}) {
  final bool ok = probabiliteCouplePlace >= kD4CouplePlaceProba;
  return VerdictSeuilD4(
    typePari: 'Couplé Placé',
    satisfait: ok,
    motif: ok
        ? 'P_CP ${_p(probabiliteCouplePlace)} ≥ '
            '${_p(kD4CouplePlaceProba)}'
        : 'P_CP ${_p(probabiliteCouplePlace)} < ${_p(kD4CouplePlaceProba)}',
    probabilitePlace: probabiliteCouplePlace,
    seuilApplique: kD4CouplePlaceProba,
  );
}

/// Applique la règle D4 du **Tiercé** : `P_T3 ≥ 40 %`.
///
/// ⚠️ D4 précise « après finalisation exacte de sa calibration ». La fonction
///    exige donc que la table fournie soit EXPLICITE : on ne décide pas sur une
///    probabilité dont on ne sait pas d'où elle vient.
VerdictSeuilD4 verdictTierceD4({
  required double probabiliteTierce,
  required TableCalibrationDecisionnelle table,
}) {
  final bool ok = probabiliteTierce >= kD4TierceProba;
  final String calibration = table.estReestimee
      ? 'calibration RÉESTIMÉE du ${_date(table.dateMesure)}'
      : 'calibration LIVRÉE de Fable';
  return VerdictSeuilD4(
    typePari: 'Tiercé',
    satisfait: ok,
    motif: '${ok ? "P_T3 ${_p(probabiliteTierce)} ≥" : "P_T3 ${_p(probabiliteTierce)} <"} '
        '${_p(kD4TierceProba)} ($calibration)',
    probabiliteGagnant: probabiliteTierce,
    seuilApplique: kD4TierceProba,
  );
}

/// Le **Quarté+** n'a AUCUN seuil D4.
///
/// Rend `null` — et non un verdict à `false` : « pas de règle » et « règle non
/// satisfaite » sont deux états différents. Le premier laisse la cascade
/// historique décider ; le second l'interdirait.
VerdictSeuilD4? verdictQuarteD4() {
  assert(kD4QuarteProba == null && !kD4QuarteAEffetDecisionnel);
  return null;
}

/// Remplacement de la « garde d'équilibre » des couplés par la probabilité.
///
/// D4 : « Le remplacement de la garde d'équilibre des couplés par les
/// probabilités correspondantes ». La garde historique comparait l'écart de
/// score (`ecartEquilibreMax = 15`) et deux scores planchers. Elle est ici
/// remplacée par les deux probabilités de couplé, sans changer la FORME de la
/// cascade : la fonction rend simplement `true` là où `estEquilibre` rendait
/// `true`, mais pour la raison probabiliste.
bool equilibreProbabilisteD4({
  required double probabiliteCoupleGagnant,
  required double probabiliteCouplePlace,
}) =>
    probabiliteCoupleGagnant >= kD4CoupleGagnantProba ||
    probabiliteCouplePlace >= kD4CouplePlaceProba;

// ── Utilitaires ─────────────────────────────────────────────────────────────

/// Formate une probabilité en pourcentage lisible (« 30 % »).
String _p(double v) => '${(v * 100.0).toStringAsFixed(1)} %';

String _date(DateTime? d) =>
    d == null ? 'date inconnue' : '${d.day}/${d.month}/${d.year}';
