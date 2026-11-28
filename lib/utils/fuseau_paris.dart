// ═══════════════════════════════════════════════════════════════════════════
//  FUSEAU EUROPE/PARIS — RÈGLE DST EUROPÉENNE EXPLICITE
//
//  OBJET : convertir un INSTANT absolu (UTC) en JOUR CALENDAIRE de Paris,
//          sans dépendre du fuseau horaire de l'appareil.
//
//  ⚠️ POURQUOI PAS `.toLocal()` : `toLocal()` rend le jour dans le fuseau de
//     la MACHINE. Mesuré : sur un serveur en UTC, la réunion du 28/11/2026
//     (minuit Paris = 23:00Z le 27/11) était lue « 27/11 » — un jour de
//     retard, qui faisait refuser tous les pronostics légitimes.
//
//  ⚠️ POURQUOI PAS UN DÉCALAGE CONSTANT : Paris vaut UTC+1 en hiver et
//     UTC+2 en été. Un `Duration(hours: 1)` constant est FAUX du dernier
//     dimanche de mars au dernier dimanche d'octobre. Mesuré : le
//     14/07/2027 à minuit Paris = 22:00Z le 14/07 ; +1 h donne 23:00 le
//     14/07, soit le MAUVAIS jour (le bon est le 15/07).
//
//  ── DOMAINE DE VALIDITÉ (à lire avant toute réutilisation) ───────────────
//    • La règle appliquée est celle de l'UNION EUROPÉENNE depuis 1996 :
//        – passage à UTC+2 : dernier DIMANCHE de MARS, à 01:00 UTC ;
//        – retour à UTC+1  : dernier DIMANCHE d'OCTOBRE, à 01:00 UTC.
//    • Elle est exacte pour toute date ≥ 1996 et pour le futur prévisible
//      (la directive 2000/84/CE n'a pas fixé de fin).
//    • Elle est FAUSSE pour les dates antérieures à 1996 : la France a connu
//      d'autres règles (et l'occupation, où Paris était UTC+2 en été avec un
//      autre calendrier). Les courses traitées ici sont contemporaines ; ce
//      domaine est donc suffisant, et il est explicite plutôt que supposé.
//    • Aux DEUX instants de bascule, l'heure locale est ambiguë ou saute.
//      Cette fonction ne sert QU'À déterminer un JOUR, jamais une heure : un
//      jour de course est arrêté à midi, très loin des 01:00 UTC de bascule.
//      L'écart d'une heure ne peut donc pas changer le jour calculé.
//    • Indépendance vis-à-vis de l'appareil : la fonction ne lit AUCUN état
//      de la plateforme. Elle ne prend que des `DateTime` en UTC et rend un
//      `DateTime` en UTC. Le résultat est identique sur tout appareil.
// ═══════════════════════════════════════════════════════════════════════════

/// Dernier dimanche d'un mois, à 00:00 UTC, pour une année et un mois donnés.
///
/// Calcul pur, sans table ni donnée externe : on part du premier jour du mois
/// suivant, on recule d'un jour, puis on recule jusqu'au dimanche.
DateTime _dernierDimancheUtc(int annee, int mois) {
  final DateTime premierJourMoisSuivant =
      (mois == 12) ? DateTime.utc(annee + 1, 1, 1) : DateTime.utc(annee, mois + 1, 1);
  final DateTime dernierJour =
      premierJourMoisSuivant.subtract(const Duration(days: 1));
  // `weekday` : lundi = 1 … dimanche = 7. On recule de (weekday % 7) jours.
  return dernierJour
      .subtract(Duration(days: dernierJour.weekday % 7))
      .toUtc();
}

/// Décalage de Paris par rapport à UTC, pour un INSTANT absolu donné.
///
/// Rend `Duration(hours: 2)` en heure d'été, `Duration(hours: 1)` sinon.
/// Déterministe, indépendant de l'appareil.
Duration decalageParisDepuisUtc(DateTime instant) {
  final DateTime utc = instant.toUtc();
  final int annee = utc.year;

  // Bornes de l'heure d'été, exprimées en UTC (01:00 UTC les deux fois).
  final DateTime debutEte =
      _dernierDimancheUtc(annee, 3).add(const Duration(hours: 1));
  final DateTime finEte =
      _dernierDimancheUtc(annee, 10).add(const Duration(hours: 1));

  // Intervalle [debutEte, finEte) : bornes incluses au début, exclues à la fin.
  final bool ete = !utc.isBefore(debutEte) && utc.isBefore(finEte);
  return Duration(hours: ete ? 2 : 1);
}

/// Ramène un INSTANT absolu à son JOUR CALENDAIRE à Paris.
///
/// Le `DateTime` rendu est exprimé en UTC à 00:00, et ses champs
/// `year`/`month`/`day` portent le jour parisien. Il ne représente donc PAS
/// un instant de minuit à Paris : c'est une DATE, pas un instant.
DateTime jourParis(DateTime instant) {
  final DateTime utc = instant.toUtc();
  final DateTime aParis = utc.add(decalageParisDepuisUtc(utc));
  return DateTime.utc(aParis.year, aParis.month, aParis.day);
}

/// Formate un INSTANT en date `AAAA-MM-JJ` du calendrier parisien.
String jourParisIso(DateTime instant) {
  final DateTime j = jourParis(instant);
  return '${j.year.toString().padLeft(4, '0')}-'
      '${j.month.toString().padLeft(2, '0')}-'
      '${j.day.toString().padLeft(2, '0')}';
}

/// Ramène un INSTANT absolu à son HEURE LOCALE à Paris.
///
/// Rend un `DateTime` dont les champs `hour`/`minute` portent l'heure
/// parisienne. Comme [jourParis], la valeur rendue est une **lecture** et non
/// un instant : ne jamais la comparer à un autre `DateTime` par `isBefore`.
DateTime heureParis(DateTime instant) {
  final DateTime utc = instant.toUtc();
  return utc.add(decalageParisDepuisUtc(utc));
}

/// Formate un INSTANT en `HH:MM` du calendrier parisien.
///
/// Une course française s'affiche à son heure de Paris, quel que soit le
/// fuseau de l'appareil : c'est la même exigence d'indépendance que pour le
/// jour, appliquée à l'heure.
String heureParisHm(DateTime instant) {
  final DateTime h = heureParis(instant);
  return '${h.hour.toString().padLeft(2, '0')}:'
      '${h.minute.toString().padLeft(2, '0')}';
}
