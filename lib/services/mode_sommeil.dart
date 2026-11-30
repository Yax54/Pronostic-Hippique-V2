// ══════════════════════════════════════════════════════════════════════════
// R21 §15 — Mode Sommeil : logique PURE de décision.
//
// ⚠️ PÉRIMÈTRE — ce fichier ne décide PAS de ce qui est « important » ou
//    « obsolète ». Ces notions sont métier et n'ont pas été validées par
//    l'utilisateur. Ce module se limite à :
//      1. lire la plage horaire DÉJÀ configurée par l'utilisateur
//         (clé existante `alerte_sommeil_v1`, format existant) ;
//      2. dire si l'instant courant est dans la plage ;
//      3. calculer le prochain instant de sortie de plage.
//
//    Les décisions « différer / abandonner » sont prises par l'appelant et
//    documentées séparément. Rien ici ne touche aux seuils, aux fréquences,
//    aux durées de conservation ou aux règles métier existantes.
//
// Aucune nouvelle règle : la sémantique horaire reproduit EXACTEMENT celle
// déjà écrite dans `alert_settings_widgets.dart` (`estEnSommeil`), à savoir
// début INCLUSIF, fin EXCLUSIVE, plage traversant minuit gérée. La seule
// différence est que l'instant est INJECTÉ (donc testable) au lieu d'être lu
// via `TimeOfDay.now()`.
// ══════════════════════════════════════════════════════════════════════════

import 'dart:convert';

/// Plage de sommeil telle que persistée par l'écran de réglages.
///
/// Format persisté (mesuré : `alert_settings_widgets.dart` l.1170-1176) :
/// ```json
/// {"actif":true,"heureDebut":22,"minuteDebut":0,"heureFin":7,"minuteFin":0}
/// ```
class PlageSommeil {
  final bool actif;
  final int heureDebut;
  final int minuteDebut;
  final int heureFin;
  final int minuteFin;

  const PlageSommeil({
    required this.actif,
    required this.heureDebut,
    required this.minuteDebut,
    required this.heureFin,
    required this.minuteFin,
  });

  /// Valeurs par défaut identiques à celles de l'écran de réglages.
  static const PlageSommeil inactive = PlageSommeil(
    actif: false,
    heureDebut: 22,
    minuteDebut: 0,
    heureFin: 7,
    minuteFin: 0,
  );

  /// Décode la valeur persistée. Toute anomalie rend `inactive` :
  /// une donnée illisible ne doit jamais bloquer les notifications.
  static PlageSommeil depuisJson(String? raw) {
    if (raw == null || raw.isEmpty) return inactive;
    try {
      final m = jsonDecode(raw);
      if (m is! Map) return inactive;
      return PlageSommeil(
        actif: m['actif'] as bool? ?? false,
        heureDebut: (m['heureDebut'] as int?) ?? 22,
        minuteDebut: (m['minuteDebut'] as int?) ?? 0,
        heureFin: (m['heureFin'] as int?) ?? 7,
        minuteFin: (m['minuteFin'] as int?) ?? 0,
      );
    } catch (_) {
      return inactive;
    }
  }

  int get debutMin => heureDebut * 60 + minuteDebut;
  int get finMin => heureFin * 60 + minuteFin;

  /// La plage traverse-t-elle minuit ? (ex. 22:00 → 07:00)
  bool get traverseMinuit => debutMin > finMin;

  /// Durée totale de la plage, en minutes.
  int get dureeMin => traverseMinuit ? (1440 - debutMin) + finMin : finMin - debutMin;

  Map<String, dynamic> toJson() => {
        'actif': actif,
        'heureDebut': heureDebut,
        'minuteDebut': minuteDebut,
        'heureFin': heureFin,
        'minuteFin': minuteFin,
      };

  String encoder() => jsonEncode(toJson());

  /// Instant (dans le même jour que [instant]) où la plage se termine,
  /// en avançant au jour suivant si nécessaire.
  DateTime _finApres(DateTime instant) {
    final fin = DateTime(
      instant.year,
      instant.month,
      instant.day,
    ).add(Duration(minutes: finMin));
    return fin;
  }

  /// L'instant [instant] est-il DANS la plage ?
  /// Début inclusif, fin exclusive — sémantique reproduite à l'identique.
  bool contient(DateTime instant) {
    if (!actif) return false;
    final nowMin = instant.hour * 60 + instant.minute;
    if (traverseMinuit) {
      return nowMin >= debutMin || nowMin < finMin;
    }
    return nowMin >= debutMin && nowMin < finMin;
  }

  /// Prochain instant où la plage se termine, strictement après [instant].
  ///
  /// C'est la borne utilisée pour décider si une notification différée
  /// peut encore être émise utilement. Retourne `null` si la plage est
  /// inactive. Si l'instant est hors plage, retourne l'instant lui-même :
  /// il n'y a rien à attendre.
  DateTime? prochaineSortie(DateTime instant) {
    if (!actif) return null;
    if (!contient(instant)) return instant;

    final nowMin = instant.hour * 60 + instant.minute;

    if (!traverseMinuit) {
      // Plage intra-journalière : la sortie est le même jour.
      return DateTime(instant.year, instant.month, instant.day)
          .add(Duration(minutes: finMin));
    }

    // Plage traversant minuit.
    if (nowMin >= debutMin) {
      // On est dans la partie « soir » → la sortie est demain matin.
      return DateTime(instant.year, instant.month, instant.day)
          .add(const Duration(days: 1))
          .add(Duration(minutes: finMin));
    }
    // On est dans la partie « matin » → la sortie est aujourd'hui.
    return _finApres(instant);
  }
}

// ══════════════════════════════════════════════════════════════════════════
// Décision de report / abandon pendant la plage de sommeil.
//
// ⚠️ AUCUNE RÈGLE NOUVELLE. La classification ci-dessous ne s'appuie que sur
//    deux données DÉJÀ présentes dans `AppAlert` :
//      - `type`        : sémantique documentée dans `alert_service.dart`
//                        (l.60-66) — « course dans < X min », « rappel de
//                        miser avant le départ », « 30 min avant départ »…
//      - `heureDepart` : heure réelle de la course, déjà portée par l'alerte.
//
//    Principe retenu, directement issu de ces deux définitions :
//      • un rappel lié au DÉPART devient sans objet dès que le départ est
//        passé. L'émettre après coup serait précisément « émettre
//        tardivement un rappel devenu obsolète » ;
//      • tout le reste (résultats, gains, décisions utilisateur, bilans) n'a
//        pas de péremption liée à une heure de course : il doit être
//        conservé puis émis à la sortie de la plage.
//
//    Ce n'est pas un choix de ma part sur « l'importance » d'une alerte :
//    c'est la conséquence mécanique de la définition de chaque type.
// ══════════════════════════════════════════════════════════════════════════

/// Issue du passage d'une alerte sous le mode Sommeil.
enum IssueSommeil {
  /// Hors plage : comportement normal, émission immédiate.
  emettreMaintenant,

  /// Dans la plage, mais l'alerte sera encore utile à la sortie :
  /// on la CONSERVE et on l'émet à la sortie.
  conserverPourLaSortie,

  /// Dans la plage et l'alerte sera déjà sans objet à la sortie :
  /// on ne l'émet pas (jamais tardivement).
  abandonnerObsolete,
}

/// Types d'alerte liés au départ d'une course — donc périssables.
/// Correspondance directe avec les commentaires de `AlertType` (l.60-66).
const Set<String> typesLiesAuDepart = {
  'courseImminente', // « course dans < X min »
  'courseCommence', // « course démarre maintenant »
  'courseEnCours', // « course en cours (rappel) »
  'rappelMise', // « rappel de miser avant le départ »
  'derniereChance', // « 30min avant départ, pas encore misé »
};

/// Décide du sort d'une alerte pendant la plage de sommeil.
///
/// [type]           nom du `AlertType` (ex. `'rappelMise'`).
/// [heureDepart]    heure réelle de la course, si connue.
/// [instant]        instant d'émission envisagé.
/// [plage]          plage de sommeil configurée par l'utilisateur.
IssueSommeil deciderSousSommeil({
  required String type,
  required DateTime? heureDepart,
  required DateTime instant,
  required PlageSommeil plage,
}) {
  // Hors plage (ou plage inactive) : rien à faire, on émet.
  if (!plage.contient(instant)) return IssueSommeil.emettreMaintenant;

  final sortie = plage.prochaineSortie(instant);
  // `contient` a rendu vrai : `prochaineSortie` ne peut pas être null.
  final sortieReelle = sortie ?? instant;

  final lieAuDepart = typesLiesAuDepart.contains(type);

  if (!lieAuDepart) {
    // Aucune péremption horaire : on conserve pour la sortie.
    return IssueSommeil.conserverPourLaSortie;
  }

  // Alerte liée au départ : on ne peut l'émettre que si le départ est
  // encore à venir À LA SORTIE de la plage.
  if (heureDepart == null) {
    // Heure de départ inconnue : impossible d'affirmer qu'elle sera
    // obsolète. On conserve plutôt que de détruire une alerte utile.
    return IssueSommeil.conserverPourLaSortie;
  }

  final encoreUtile = heureDepart.isAfter(sortieReelle);
  return encoreUtile
      ? IssueSommeil.conserverPourLaSortie
      : IssueSommeil.abandonnerObsolete;
}

