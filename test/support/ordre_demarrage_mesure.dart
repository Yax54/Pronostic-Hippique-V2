// ═══════════════════════════════════════════════════════════════════════════
//  CHANTIER 56 / LOT 1 — ORDRE DE DÉMARRAGE MESURÉ DANS LE GRAPHE D'APPELS
//
//  ══ POURQUOI CE FICHIER EXISTE ═══════════════════════════════════════════
//
//    Deux tests structurels antérieurs — L2-1.1a et R1-T5 — mesuraient l'ordre
//    d'initialisation par `indexOf` sur le TEXTE de `lib/main.dart` :
//      · L2-1.1a : `charger()` de L0 doit précéder `runApp(` ;
//      · R1-T5   : `IaArchiveService.charger()` doit suivre
//                `IaMemoryService.init()` et précéder `runApp(`.
//
//    ⚠️ LA MESURE A CHANGÉ DE SENS, PAS LE CONTRAT. `main.dart` porte
//       désormais DEUX `runApp(` réels : l'un dans le bloc de récupération
//       (défaut d'amorçage), l'autre sur le démarrage normal. `indexOf` rend la
//       PREMIÈRE occurrence textuelle — celle du chemin de RÉCUPÉRATION — et
//       compare donc un appel situé dans `_initialiserConsommateurs()` (bien
//       plus bas dans le fichier) à un `runApp(` qui n'est pas celui du chemin
//       normal. La mesure échoue alors que l'ordre réel est correct.
//
//    ⚠️ CE QU'IL NE FAUT PAS FAIRE : remplacer `indexOf` par un autre
//       `indexOf`, ou retirer `runApp(` de la recherche. Ce serait faire passer
//       le test en changeant ce qu'il mesure, tout en prétendant qu'il mesure
//       la même chose.
//
//    ✅ CE QUE CE FICHIER FAIT : il mesure l'ordre là où il est RÉELLEMENT
//       défini — dans le GRAPHE D'APPELS, sur les DEUX chemins de démarrage.
//       Le contrat fonctionnel historique est conservé mot pour mot :
//         · le chargement L0 a lieu AVANT que l'interface normale ne soit
//           construite ;
//         · l'archive est chargée APRÈS l'initialisation de la mémoire IA et
//           AVANT que l'interface normale ne soit construite.
//
//  ⚠️ LIMITE DÉCLARÉE : c'est une analyse de SOURCE, pas une exécution. Elle
//     prouve un câblage, pas un comportement observable à l'écran. Le
//     comportement est mesuré séparément par L2-1.1b et par les groupes M/P.
// ═══════════════════════════════════════════════════════════════════════════

import 'dart:io';

/// Résultat d'une mesure d'ordre sur un chemin de démarrage.
class MesureOrdreDemarrage {
  MesureOrdreDemarrage({
    required this.chemin,
    required this.positions,
    required this.manquants,
  });

  /// Nom lisible du chemin mesuré (normal, récupération).
  final String chemin;

  /// Position du marqueur dans le CORPS de la fonction de démarrage.
  final Map<String, int> positions;

  /// Marqueurs introuvables : une mesure incomplète n'est jamais un succès.
  final List<String> manquants;

  bool get complet => manquants.isEmpty;

  /// Vrai si [avant] précède [apres]. Lève si l'un des deux manque : on ne
  /// conclut pas un ordre sur une mesure absente.
  bool precede(String avant, String apres) {
    if (manquants.contains(avant) || manquants.contains(apres)) {
      throw StateError('mesure incomplète sur « $chemin » : '
          'manquants=${manquants.join(", ")}');
    }
    return positions[avant]! < positions[apres]!;
  }

  @override
  String toString() => 'MesureOrdreDemarrage($chemin, $positions, '
      'manquants=$manquants)';
}

/// Retire les commentaires de ligne et de bloc d'un source Dart.
///
/// ⚠️ INDISPENSABLE, ET DÉJÀ LA RAISON D'UN COMMENTAIRE DANS L2-1.1a :
///    `main.dart` PARLE de `runApp()` et de `charger()` dans ses commentaires,
///    souvent AVANT l'appel réel. Mesurer sur le texte brut reviendrait à
///    mesurer la documentation.
String retirerCommentaires(String source) {
  final sb = StringBuffer();
  var i = 0;
  var dansChaine = false;
  String? guillemet;
  while (i < source.length) {
    final c = source[i];
    final suivant = i + 1 < source.length ? source[i + 1] : '';

    if (dansChaine) {
      sb.write(c);
      if (c == r'\') {
        // Caractère échappé : on recopie l'échappement et le suivant.
        if (suivant.isNotEmpty) {
          sb.write(suivant);
          i += 2;
          continue;
        }
      } else if (c == guillemet) {
        dansChaine = false;
      }
      i++;
      continue;
    }

    if (c == "'" || c == '"') {
      dansChaine = true;
      guillemet = c;
      sb.write(c);
      i++;
      continue;
    }

    if (c == '/' && suivant == '/') {
      // Commentaire de ligne : on saute jusqu'au saut de ligne.
      while (i < source.length && source[i] != '\n') {
        i++;
      }
      continue;
    }

    if (c == '/' && suivant == '*') {
      // Commentaire de bloc : on saute jusqu'à la fermeture.
      i += 2;
      while (i + 1 < source.length &&
          !(source[i] == '*' && source[i + 1] == '/')) {
        i++;
      }
      i += 2;
      continue;
    }

    sb.write(c);
    i++;
  }
  return sb.toString();
}

/// Extrait le CORPS d'une fonction déclarée `Future<void> nom(` dans [source].
///
/// Rend une chaîne vide si la fonction est absente — l'appelant doit alors
/// traiter le marqueur comme MANQUANT plutôt que comme « position zéro », qui
/// serait un faux succès.
String corpsDeFonction(String source, String nom) {
  final motif = RegExp(
    r'(?:Future<void>|void)\s+' + RegExp.escape(nom) + r'\s*\(',
  );
  final m = motif.firstMatch(source);
  if (m == null) return '';

  // On avance jusqu'à l'accolade ouvrante du corps.
  var i = m.end;
  while (i < source.length && source[i] != '{') {
    i++;
  }
  if (i >= source.length) return '';

  final debut = i;
  var profondeur = 0;
  while (i < source.length) {
    final c = source[i];
    if (c == '{') profondeur++;
    if (c == '}') {
      profondeur--;
      if (profondeur == 0) {
        return source.substring(debut, i + 1);
      }
    }
    i++;
  }
  // Corps non refermé : on rend ce qu'on a, l'appelant verra l'incohérence.
  return source.substring(debut);
}

/// Lit `lib/main.dart` une seule fois et le rend SANS COMMENTAIRES.
String lireMainSansCommentaires() {
  final brut = File('lib/main.dart').readAsStringSync();
  return retirerCommentaires(brut);
}

/// Mesure l'ordre des [marqueurs] dans [corps], en position RELATIVE.
///
/// Rend `-1` pour un marqueur absent, et l'inscrit dans `manquants`.
MesureOrdreDemarrage mesurer({
  required String chemin,
  required String corps,
  required Map<String, String> marqueurs,
}) {
  final positions = <String, int>{};
  final manquants = <String>[];
  for (final entree in marqueurs.entries) {
    final p = corps.indexOf(entree.value);
    if (p < 0) {
      manquants.add(entree.key);
      positions[entree.key] = -1;
    } else {
      positions[entree.key] = p;
    }
  }
  return MesureOrdreDemarrage(
    chemin: chemin,
    positions: positions,
    manquants: manquants,
  );
}

/// Extrait le corps d'une MÉTHODE (ex. `_initialiser`) déclarée
/// `Future<void> nom() async {` dans une classe d'état.
///
/// ⚠️ Distinct de [corpsDeFonction] : une méthode peut être précédée d'une
///    annotation (`@override`) et ne pas être de forme top-level. On cherche
///    donc `Future<void>` ou `void` suivi du nom, où qu'ils soient.
String corpsDeMethode(String source, String nom) => corpsDeFonction(source, nom);
