// ═══════════════════════════════════════════════════════════════════════════
//  PROBABILITÉ IMPLICITE D'UN PARI — É10 renforcée / NA-19 (PC-08)
//
//  Raccorde `utils/probabilites_marche.dart` aux données d'une course :
//  construit le champ à partir des cotes RÉELLEMENT présentes, puis applique à
//  chaque type de pari sa condition de paiement.
//
//  Ce fichier ne calcule AUCUN montant, ne lit AUCUN score IA et ne remplace
//  AUCUNE cote absente. Quand le champ est inexploitable, la probabilité est
//  `null` : l'écran affiche « probabilité inconnue ».
//
//  Conditions de paiement (règlement des paris) :
//    Simple Gagnant   1er ;
//    Simple Placé     2 premiers si 4 à 7 inscrits, 3 premiers si 8 et plus ;
//    Couplé Gagnant   les deux chevaux aux deux premières places ;
//    Couplé Placé     les deux chevaux parmi les trois premiers ;
//    Tiercé / Quarté+ / Quinté+   tous les chevaux aux 3 / 4 / 5 premières
//                     places, ORDRE INDIFFÉRENT (le rapport Désordre paie) ;
//    Gagnant+Placé    deux composantes : la probabilité rendue est celle
//                     qu'AU MOINS le Placé soit payé.
// ═══════════════════════════════════════════════════════════════════════════

import '../models/zt_models.dart';
import '../utils/probabilites_marche.dart';

/// Probabilité implicite d'un pari, ou raison de son absence.
class ProbabilitePariMarche {
  const ProbabilitePariMarche._({
    this.fraction,
    this.precision = '',
    this.motifChamp,
    this.typeNonCouvert = false,
  });

  /// Entre 0 et 1 ; `null` si inconnue.
  final double? fraction;

  /// Ce que la probabilité couvre exactement (« désordre inclus »…), ou `''`.
  final String precision;

  /// Pourquoi le champ n'a pas permis le calcul, s'il ne l'a pas permis.
  final MotifChampMarche? motifChamp;

  /// Le type de pari n'a pas de condition de paiement définie ici.
  final bool typeNonCouvert;

  bool get connue => fraction != null;

  /// Libellé complet : « marché ≈ 12 % (désordre inclus) » ou
  /// « probabilité inconnue ».
  String get libelle {
    final base = libelleProbabiliteMarche(fraction);
    if (fraction == null || precision.isEmpty) return base;
    return '$base ($precision)';
  }

  static const ProbabilitePariMarche inconnue = ProbabilitePariMarche._();
}

/// Cote exploitable d'un partant, lue sur le TEXTE fourni par la source.
///
/// `ZtPartant.coteDecimale` rend la sentinelle 99 quand la cote est absente ;
/// la lire ici ferait passer une absence pour une cote de 99. Le texte vide ou
/// illisible donne `null`.
double? coteExploitable(ZtPartant p) {
  final t = p.cote.trim();
  if (t.isEmpty) return null;
  final v = double.tryParse(t.replaceAll(',', '.'));
  if (v == null || v.isNaN || v.isInfinite || !(v > 1.0)) return null;
  return v;
}

/// Champ de la course : tous les chevaux qui courent, avec leur cote.
LectureChampMarche lireChampDeLaCourse(ZtCourse course) {
  final cotes = <String, double?>{};
  for (final p in course.partants) {
    if (p.estHorsCourse) continue;
    cotes[p.numero] = coteExploitable(p);
  }
  return lireChampMarche(cotes);
}

/// Nombre de chevaux qu'un type de pari demande ; `null` si le type n'est pas
/// couvert.
int? nbChevauxPourProbabilite(String typePari) {
  switch (typePari) {
    case 'Simple Gagnant':
    case 'Simple Placé':
    case 'Gagnant+Placé':
      return 1;
    case 'Couplé Gagnant':
    case 'Couplé Placé':
      return 2;
    case 'Tiercé':
      return 3;
    case 'Quarté+':
      return 4;
    case 'Quinté+':
      return 5;
    default:
      return null;
  }
}

/// Probabilité implicite du marché pour [typePari] joué sur [numeros].
///
/// [numeros] : exactement le nombre de chevaux que le type demande, tous
/// distincts et tous présents dans le champ ; sinon la probabilité est
/// inconnue.
ProbabilitePariMarche probabilitePariMarche({
  required ZtCourse course,
  required String typePari,
  required List<String> numeros,
}) {
  final requis = nbChevauxPourProbabilite(typePari);
  if (requis == null) {
    return const ProbabilitePariMarche._(typeNonCouvert: true);
  }
  if (numeros.length != requis) return ProbabilitePariMarche.inconnue;

  final lecture = lireChampDeLaCourse(course);
  final champ = lecture.champ;
  if (champ == null) {
    return ProbabilitePariMarche._(motifChamp: lecture.motif);
  }

  // Le règlement compte les chevaux INSCRITS sur la liste officielle, non
  // partants compris.
  final placesSimple = placesPayeesSimplePlace(course.partants.length);

  switch (typePari) {
    case 'Simple Gagnant':
      return ProbabilitePariMarche._(fraction: champ.gagnant(numeros.first));
    case 'Simple Placé':
      return ProbabilitePariMarche._(
        fraction: champ.tousDansLesPremiers(numeros, placesSimple),
        precision: '$placesSimple premières places',
      );
    case 'Gagnant+Placé':
      return ProbabilitePariMarche._(
        fraction: champ.tousDansLesPremiers(numeros, placesSimple),
        precision: 'au moins le Placé',
      );
    case 'Couplé Gagnant':
      return ProbabilitePariMarche._(
        fraction: champ.tousDansLesPremiers(numeros, 2),
      );
    case 'Couplé Placé':
      return ProbabilitePariMarche._(
        fraction: champ.tousDansLesPremiers(numeros, 3),
      );
    case 'Tiercé':
    case 'Quarté+':
    case 'Quinté+':
      return ProbabilitePariMarche._(
        fraction: champ.tousDansLesPremiers(numeros, requis),
        precision: 'désordre inclus',
      );
    default:
      return const ProbabilitePariMarche._(typeNonCouvert: true);
  }
}
