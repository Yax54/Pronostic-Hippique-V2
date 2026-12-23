// ═══════════════════════════════════════════════════════════════════════════
//  ★ MANDAT 23/12 — LECTURE FINANCIÈRE COMMUNE D'UN TICKET
//
//  ── LE DÉFAUT MESURÉ QU'ELLE SUPPRIME ────────────────────────────────────
//
//  Trois sites de `lib/screens/ia_performance_screen.dart` (P6, P7, badges)
//  calculaient un « gain net » par la formule :
//
//      final cote = tc.cote > 0 ? tc.cote : 2.0;
//      gainNet = tc.isGagne == true ? (mise * cote - mise) : -mise;
//
//  Le repli `: 2.0` est un gain INVENTÉ : quand la cote du ticket est
//  inconnue (`0.0`), l'application fabriquait une cote de 2,00 et en
//  déduisait un montant qui n'a jamais été établi par personne. Ce montant
//  entrait dans les statistiques par type, y était PERSISTÉ et affiché.
//
//  ── LA RÈGLE APPLIQUÉE ICI ────────────────────────────────────────────────
//
//  Trois états, jamais confondus :
//
//    • ÉTABLI   — un montant démontré existe (verdict officiel, gain manuel,
//                 perte démontrée, remboursement). On le lit, on ne le
//                 recalcule pas.
//    • INDÉTERMINÉ — aucun montant fiable. Aucune cote de secours n'est
//                 inventée, aucune valeur par défaut n'est substituée.
//    • ZÉRO DÉMONTRÉ — une perte de 10 € donne 0 € de brut et −10 € de net ;
//                 ce zéro-là est un RÉSULTAT, distinct de « je ne sais pas ».
//
//  ⚠️ CE FICHIER N'IMPORTE PAS `gain_pmu_types.dart`.
//     La garde B-0 est une liste FERMÉE de neuf importateurs, comparée par
//     ÉGALITÉ : un dixième ferait échouer `test/b0_gain_pmu_types_test.dart`.
//     La distinction des états passe donc par des booléens DÉRIVÉS de champs
//     déjà persistés (`etatGain`, `montantGainManuel`, `rapportsAttribues`,
//     `remboursementPmu`), jamais par un import du socle.
//
//  ⚠️ CE FICHIER NE CONTIENT AUCUNE FORMULE PMU.
//     Il ne sélectionne aucun rapport, n'additionne aucun dividende, ne
//     recalcule aucun retour. Il LIT des montants déjà établis.
// ═══════════════════════════════════════════════════════════════════════════

import '../models/pmu_models.dart';
import 'alert_service.dart';

/// Lecture financière d'un ticket : montants séparés et état explicite.
///
/// `null` = INDÉTERMINÉ. Jamais `0.0` par défaut : confondre le zéro démontré
/// et l'absence de donnée est précisément le défaut que ce type interdit.
class LectureFinanciereTicket {
  /// Gain BRUT établi (ce qui est tombé). `null` = indéterminé.
  final double? brut;

  /// Remboursement établi. `null` = aucun remboursement. Jamais fondu dans
  /// [brut] : un remboursement n'est pas un gain.
  final double? remboursement;

  /// Mise réellement engagée. `null` = inconnue.
  final double? mise;

  /// Vrai si un résultat ÉTABLI existe (gain, perte ou remboursement).
  final bool estDetermine;

  /// Vrai si la perte est ÉTABLIE.
  final bool estPerte;

  /// Vrai si le remboursement est ÉTABLI.
  final bool estRembourse;

  const LectureFinanciereTicket({
    this.brut,
    this.remboursement,
    this.mise,
    this.estDetermine = false,
    this.estPerte = false,
    this.estRembourse = false,
  });

  /// Lecture indéterminée : aucun montant n'est affirmé.
  const LectureFinanciereTicket.indetermine()
      : brut = null,
        remboursement = null,
        mise = null,
        estDetermine = false,
        estPerte = false,
        estRembourse = false;

  /// Total effectivement reversé : brut + remboursement.
  ///
  /// `null` si rien n'est établi. Un remboursement intégral rend donc la mise
  /// et le net vaut 0 € : ce n'est JAMAIS une perte.
  double? get totalReverse {
    if (brut == null && remboursement == null) return null;
    return (brut ?? 0.0) + (remboursement ?? 0.0);
  }

  /// Résultat NET établi : total reversé − mise engagée.
  ///
  /// `null` si la mise ou le total reversé manquent : mieux vaut « indéterminé »
  /// qu'un net inventé.
  double? get net {
    final reverse = totalReverse;
    if (reverse == null) return null;
    final m = mise;
    if (m == null || m <= 0) return null;
    return reverse - m;
  }

  /// Contribution à retenir dans une somme de gains nets PAR TYPE.
  ///
  /// `null` = ne rien compter (le ticket reste hors des dénominateurs).
  double? get contributionNeuve => estDetermine ? net : null;

  @override
  String toString() => 'LectureFinanciereTicket(brut=$brut, '
      'remb=$remboursement, mise=$mise, determine=$estDetermine, '
      'perte=$estPerte, rembourse=$estRembourse, net=$net)';
}

/// Vrai si le verdict officiel d'un ticket suivi est `perdu`.
///
/// Comparaison par NOM d'état, sans importer le socle : `EtatGain.name` est
/// une chaîne stable, `toJson()` du même enum rend exactement `name`.
bool _verdictPerdu(TrackedCourse c) =>
    c.etatGain?.name == 'perdu';

/// Vrai si le verdict officiel d'un ticket suivi est `rembourse`.
bool _verdictRembourse(TrackedCourse c) =>
    c.etatGain?.name == 'rembourse';

/// Vrai si le verdict officiel d'un ticket suivi est `attribue`.
bool _verdictAttribue(TrackedCourse c) =>
    c.etatGain?.name == 'attribue';

/// Vrai si le verdict officiel d'un ticket suivi est `nonDetermine`.
bool _verdictNonDetermine(TrackedCourse c) =>
    c.etatGain?.name == 'nonDetermine';

/// Lecture financière d'un ticket SUIVI (`TrackedCourse`).
///
/// Priorité, dans cet ordre : verdict officiel → gain manuel → lecture
/// historique SANS cote de secours.
LectureFinanciereTicket lectureFinanciereDuSuivi(TrackedCourse c) {
  final mise = c.miseTotaleEngagee;

  // ── ① VERDICT OFFICIEL : il prime, et il est COMPLET ───────────────────
  if (c.etatGain != null) {
    if (_verdictNonDetermine(c)) {
      // Le moteur n'a pas pu conclure : aucun montant.
      return const LectureFinanciereTicket.indetermine();
    }
    if (_verdictPerdu(c)) {
      // Perte ÉTABLIE : 0 € de brut, net = −mise (si la mise est connue).
      return LectureFinanciereTicket(
        brut: 0.0,
        mise: mise,
        estDetermine: true,
        estPerte: true,
      );
    }
    if (_verdictRembourse(c)) {
      // Mise rendue : ce n'est ni un gain ni une perte.
      final remb = c.remboursementPmu ?? mise;
      return LectureFinanciereTicket(
        brut: 0.0,
        remboursement: remb,
        mise: mise,
        estDetermine: true,
        estRembourse: true,
      );
    }
    if (_verdictAttribue(c)) {
      // Montant officiel : celui DÉJÀ établi par les rapports attribués.
      final brut = c.gainRetenuBrut;
      if (brut == null) {
        // `attribue` sans rapport sommable : rien d'affirmable.
        return const LectureFinanciereTicket.indetermine();
      }
      final remb = c.remboursementPmu;
      return LectureFinanciereTicket(
        brut: brut,
        remboursement: remb,
        mise: mise,
        estDetermine: true,
      );
    }
  }

  // ── ② GAIN MANUEL : déclaration de l'utilisateur, elle prime le calcul ──
  final manuel = c.montantGainManuel;
  if (manuel != null) {
    return LectureFinanciereTicket(
      brut: manuel,
      remboursement: c.remboursementPmu,
      mise: mise,
        estDetermine: true,
      );
  }

  // ── ③ LECTURE HISTORIQUE — ★ AUCUNE COTE DE SECOURS ────────────────────
  //
  //   Si la cote est inconnue (`<= 0`), on ne fabrique RIEN : le ticket est
  //   indéterminé. C'est exactement le repli `: 2.0` qui disparaît ici.
  if (c.isGagne == null) {
    return const LectureFinanciereTicket.indetermine();
  }
  if (c.isGagne == false) {
    return LectureFinanciereTicket(
      brut: 0.0,
      mise: mise,
      estDetermine: true,
      estPerte: true,
    );
  }
  // isGagne == true : il faut une cote RÉELLE pour chiffrer le retour.
  if (c.cote <= 0) return const LectureFinanciereTicket.indetermine();
  if (mise == null || mise <= 0) {
    return const LectureFinanciereTicket.indetermine();
  }
  final brut = mise * c.cote;
  return LectureFinanciereTicket(
    brut: brut,
    remboursement: c.remboursementPmu,
    mise: mise,
        estDetermine: true,
      );
}

/// Lecture financière d'une prédiction utilisateur (`UserPrediction`).
///
/// Utilisée par `PmuProvider._syncStatsTypesIA()`, qui transmettait jusqu'ici
/// `p.gainNet` — une valeur qui, pour un ticket Gagnant+Placé gagné sans gain
/// officiel, valait (cote × une composante) − une composante. Le modèle porte
/// désormais `gainRetenuBrut` / `resultatNet`, qui respectent la priorité
/// officielle ; on les LIT au lieu de recalculer.
LectureFinanciereTicket lectureFinanciereDeLaPrediction(UserPrediction p) {
  final mise = p.miseTotaleEngagee;
  final etat = p.etatGain;
  if (etat != null && etat.name == 'nonDetermine') {
    return const LectureFinanciereTicket.indetermine();
  }
  final brut = p.gainRetenuBrut;
  if (brut != null) {
    final remb = p.remboursementRetenu;
    return LectureFinanciereTicket(
      brut: brut,
      remboursement: remb,
      mise: mise,
        estDetermine: true,
      );
  }
  // Pas de montant retenu : la perte peut néanmoins être DÉMONTRÉE.
  if (p.isCorrect == false) {
    return LectureFinanciereTicket(
      brut: 0.0,
      mise: mise,
      estDetermine: true,
      estPerte: true,
    );
  }
  // Remboursement établi sans gain : ce n'est ni une perte ni un gain.
  if (p.aUnRemboursementEtabli) {
    final remb = p.remboursementRetenu;
    return LectureFinanciereTicket(
      brut: 0.0,
      remboursement: remb,
      mise: mise,
      estDetermine: true,
      estRembourse: true,
    );
  }
  // ── ④ DERNIÈRE BRANCHE : la COTE RÉELLEMENT ENREGISTRÉE du ticket ───────
  //
  //   La branche historique du modèle (`gainNet`, branche ④) chiffre le retour
  //   par `cote × mise`. Elle est CONSERVÉE, mais à deux conditions STRICTES
  //   qui l'empêchent de redevenir un gain inventé :
  //     • `cote > 0` — une cote inconnue n'est JAMAIS remplacée par une
  //       valeur de secours (le repli `: 2.0` a disparu) ;
  //     • `gainGagnantPlaceEtabli` — sur un Gagnant+Placé, `cote × mise`
  //       appliquerait le grand rapport à UNE composante alors que le ticket
  //       en engage DEUX : c'est exactement le gain fictif que B1-T12 a
  //       interdit. La garde est celle du modèle, pas une règle locale.
  if (p.isCorrect == true &&
      p.gainGagnantPlaceEtabli &&
      p.cote > 0 &&
      mise != null &&
      mise > 0) {
    final brut = p.cote * mise;
    return LectureFinanciereTicket(
      brut: brut,
      remboursement: p.remboursementRetenu,
      mise: mise,
      estDetermine: true,
    );
  }
  return const LectureFinanciereTicket.indetermine();
}

// ═══════════════════════════════════════════════════════════════════════════
//  ★ MANDAT 23/12 — IDENTITÉ STABLE D'UN TICKET, POUR LE DÉDOUBLONNAGE
//
//  « Profil et suivi liés comptent une fois. Deux vrais tickets identiques
//  comptent deux fois. »
//
//  Le même pari peut être transmis par DEUX producteurs : le profil
//  (`PmuProvider._syncStatsTypesIA`) et le suivi (`TrackedCourse`). Quand le
//  suivi porte `idTicketLie`, cette clé est l'`id` de la prédiction jumelle :
//  les deux chemins produisent donc EXACTEMENT la même chaîne, et la
//  déduplication de `IaMemoryService` les ramène à une seule contribution.
//
//  Deux tickets réellement distincts portent deux identités distinctes : ils
//  comptent deux fois, comme l'exige la règle.
//
//  `null` = identité inconnue ⇒ l'entrée est toujours comptée (on ne peut pas
//  prouver un doublon).
// ═══════════════════════════════════════════════════════════════════════════

/// Identité du ticket SUIVI, ou `null` si elle est inconnue.
///
/// Priorité : le lien explicite vers la prédiction du profil (`idTicketLie`)
/// — c'est LUI qui permet la déduplication entre les deux producteurs — puis
/// la clé de stockage du suivi (`storageKey`), qui distingue deux tickets
/// suivis réellement différents.
String? cleIdentiteDeSuivi(TrackedCourse c) {
  final lie = c.idTicketLie;
  if (lie != null && lie.isNotEmpty) return 'profil:$lie';
  final cle = c.storageKey;
  if (cle != null && cle.isNotEmpty) return 'suivi:$cle';
  return null;
}

/// Identité du ticket de PROFIL, ou `null` si elle est inconnue.
///
/// L'`id` d'une `UserPrediction` est exactement ce que porte `idTicketLie`
/// côté suivi : les deux clés se rencontrent donc caractère pour caractère.
String? cleIdentiteDeLaPrediction(UserPrediction p) =>
    p.id.isEmpty ? null : 'profil:${p.id}';
