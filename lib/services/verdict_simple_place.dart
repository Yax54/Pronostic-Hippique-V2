// ═══════════════════════════════════════════════════════════════════════════
//  VERDICT DU SIMPLE PLACÉ DEPUIS UNE ARRIVÉE — É10 renforcée
//
//  RÈGLE (règlement des paris, « e-Simple Placé », l. 1251-1258 et 1270-1273)
//    • de 4 à 7 chevaux INSCRITS sur la liste officielle : payé si le cheval
//      est classé PREMIER ou DEUXIÈME ;
//    • 8 inscrits et plus : payé s'il est classé premier, deuxième ou
//      TROISIÈME ;
//    • dead-heat : ont droit au rapport les chevaux CLASSÉS à ces places. Deux
//      ex æquo partagent le même rang ; le cheval suivant prend le rang
//      d'après (1, 1, 3) et non le rang immédiatement supérieur.
//  Le règlement distingue les chevaux « inscrits » des chevaux « ayant
//  effectivement participé » : un non-partant reste un inscrit.
//
//  DÉFAUT CORRIGÉ (reproduit sur l'écran réel, journal
//  `E10_PLACES_PAYEES_AVANT_correction.log`) : `mes_paris_screen.dart` comptait
//  les chevaux JOUÉS (`numerosJoues.length`, soit 1 pour un pari simple) à la
//  place des inscrits. Un Simple Placé n'était donc jamais payé à la 3e place.
//  La branche Gagnant+Placé prenait toujours les trois premiers, même de 4 à 7
//  inscrits.
//
//  CE FICHIER NE CALCULE AUCUN MONTANT. Il ne dit que « classé à une place
//  payée » ou non. Les cas de remboursement (trop peu de chevaux ayant couru,
//  cheval non partant) relèvent du moteur officiel et ne sont pas décidés ici.
// ═══════════════════════════════════════════════════════════════════════════

import '../utils/probabilites_marche.dart' show placesPayeesSimplePlace;

/// Rang officiel de [numero] (1 = premier), ex æquo compris ; `null` s'il ne
/// figure pas à l'arrivée.
///
/// [groupes] : structure officielle exacte quand elle est connue (un groupe par
/// rang, plusieurs chevaux dans un groupe = ex æquo). Sinon le rang est la
/// position dans la liste plate [arrivee], qui ne peut pas représenter un
/// ex æquo.
int? rangOfficielDansArrivee({
  required int numero,
  required List<int> arrivee,
  List<List<int>>? groupes,
}) {
  if (groupes != null && groupes.isNotEmpty) {
    var rang = 1;
    for (final g in groupes) {
      if (g.contains(numero)) return rang;
      rang += g.length;
    }
    return null;
  }
  final i = arrivee.indexOf(numero);
  return i < 0 ? null : i + 1;
}

/// Vrai si [numero] est classé à une place payée au Simple Placé.
///
/// [nbInscrits] : nombre de chevaux inscrits, non-partants compris. Le nombre
/// de chevaux classés en est une borne inférieure : s'il lui est supérieur
/// (donnée d'inscrits manquante ou partielle), c'est lui qui est retenu.
bool estClassePlaceSimplePlace({
  required int numero,
  required List<int> arrivee,
  List<List<int>>? groupes,
  required int nbInscrits,
}) {
  final rang = rangOfficielDansArrivee(
      numero: numero, arrivee: arrivee, groupes: groupes);
  if (rang == null) return false;
  final inscrits = nbInscrits < arrivee.length ? arrivee.length : nbInscrits;
  return rang <= placesPayeesSimplePlace(inscrits);
}
