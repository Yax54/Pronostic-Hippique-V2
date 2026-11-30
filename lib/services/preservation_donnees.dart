// ══════════════════════════════════════════════════════════════════════════
// R21 §3 (D18) — PRÉSERVATION DES DONNÉES DÉTECTÉES COMME CORROMPUES.
//
// PROBLÈME POSÉ
//   Quand `IaMemoryService._load()` n'arrive pas à relire un état persistant
//   (poids, seuils), il repart de valeurs PAR DÉFAUT, puis le `_save()`
//   suivant réécrit le disque. Le texte illisible — seul témoin des données
//   réellement acquises — était alors détruit définitivement.
//
// CE QUE CE MODULE FAIT — ET NE FAIT PAS
//   Il conserve, pour CHAQUE incident distinct, le texte ORIGINAL tel qu'il a
//   été trouvé sur le disque. Il ne l'interprète pas, ne le normalise pas, ne
//   le tronque pas, ne le résume pas.
//
//   Aucune règle fonctionnelle n'est introduite ici. En particulier :
//     • AUCUN plafond de nombre d'incidents ;
//     • AUCUNE durée de conservation ;
//     • AUCUNE purge automatique ;
//     • AUCUNE règle de remplacement d'une entrée par une autre ;
//     • AUCUNE récupération automatique (rien n'est relu pour décider).
//
//   Les deux seules règles appliquées sont celles de la demande :
//     (a) « chaque incident distinct » est préservé ⇒ AJOUT SEUL, jamais de
//         remplacement (le premier témoin n'a pas priorité sur le suivant,
//         contrairement à la politique non validée qui avait été introduite) ;
//     (b) « sans duplication inutile » ⇒ un texte DÉJÀ conservé à l'identique
//         n'est pas ajouté une seconde fois. Ce n'est pas une politique de
//         rétention : c'est l'identité du contenu. Deux textes identiques
//         SONT la même donnée.
//
// CONSÉQUENCE ASSUMÉE ET À ARBITRER (§2 de la demande)
//   Cette liste n'a pas de limite par construction. Elle ne grossit que lors
//   d'un incident de désérialisation, ce qui est un événement rare. Sa taille
//   dépend du nombre d'incidents DISTINCTS rencontrés. Aucun plafond n'a été
//   fixé de ma propre initiative : c'est une décision fonctionnelle qui
//   t'appartient. Les options sont présentées dans le rapport.
//
// SÉCURITÉ DU CODAGE
//   L'identité d'une entrée est le SHA-256 du texte original. Elle ne sert
//   qu'à reconnaître une répétition. Elle n'entre dans aucun calcul de l'IA.
// ══════════════════════════════════════════════════════════════════════════

import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';

/// Une donnée conservée parce qu'elle n'a pas pu être relue.
///
/// Le champ [texte] est le contenu EXACT trouvé sur le disque. Il n'est jamais
/// réécrit ailleurs : c'est la seule preuve exploitable pour reconstituer les
/// valeurs perdues.
@immutable
class EntreePreservation {
  /// SHA-256 (hexadécimal) de [texte] encodé en UTF-8.
  /// Sert UNIQUEMENT à reconnaître une répétition à l'identique.
  final String empreinte;

  /// Contenu ORIGINAL, octet pour octet.
  final String texte;

  /// Clé de stockage d'où ce contenu a été lu (`ia_poids_v3`, `ia_seuils_v1`…).
  /// Permet de rattacher un témoin à sa donnée d'origine.
  final String origine;

  /// Motif lisible de l'échec de lecture (diagnostic).
  final String motif;

  /// Date d'observation, au format ISO-8601. Strictement informative.
  final String horodatage;

  const EntreePreservation({
    required this.empreinte,
    required this.texte,
    required this.origine,
    required this.motif,
    required this.horodatage,
  });

  /// Construit une entrée en calculant l'empreinte du texte.
  factory EntreePreservation.creer({
    required String texte,
    required String origine,
    required String motif,
    DateTime? instant,
  }) {
    return EntreePreservation(
      empreinte: empreinteDe(texte),
      texte: texte,
      origine: origine,
      motif: motif,
      horodatage: (instant ?? DateTime.now()).toIso8601String(),
    );
  }

  /// Empreinte stable d'un texte. Utilisée pour l'identité de contenu.
  static String empreinteDe(String texte) =>
      sha256.convert(utf8.encode(texte)).toString();

  Map<String, dynamic> toJson() => <String, dynamic>{
        'e': empreinte,
        't': texte,
        'o': origine,
        'm': motif,
        'h': horodatage,
      };

  /// Lecture TOLÉRANTE. Rend `null` si l'entrée est inexploitable — l'appelant
  /// l'écarte alors SEULE, sans perdre les autres entrées.
  static EntreePreservation? depuisJson(Object? brut) {
    if (brut is! Map) return null;
    final Object? t = brut['t'];
    if (t is! String) return null; // sans le texte original, rien à préserver
    return EntreePreservation(
      // L'empreinte est RECALCULÉE depuis le texte plutôt que lue : si le champ
      // stocké était altéré, l'identité resterait exacte.
      empreinte: empreinteDe(t),
      texte: t,
      origine: brut['o'] is String ? brut['o'] as String : '',
      motif: brut['m'] is String ? brut['m'] as String : '',
      horodatage: brut['h'] is String ? brut['h'] as String : '',
    );
  }
}

/// Résultat d'une tentative d'ajout. Rend le motif visible : aucun ajout n'est
/// silencieux, qu'il ait eu lieu ou non.
@immutable
class ResultatPreservation {
  /// Liste résultante. Contient TOUJOURS toutes les entrées antérieures.
  final List<EntreePreservation> entrees;

  /// `true` si l'entrée a été ajoutée, `false` si elle était déjà présente.
  final bool ajoutee;

  /// `true` si l'opération n'a pas pu traiter l'entrée (elle n'est alors pas
  /// préservée et NE DOIT PAS être perdue en mémoire par l'appelant).
  final bool echec;

  const ResultatPreservation({
    required this.entrees,
    required this.ajoutee,
    this.echec = false,
  });
}

/// ─────────────────────────────────────────────────────────────────────────
///  RÈGLE APPLIQUÉE AUX AJOUTS
///
///  • toutes les entrées existantes sont CONSERVÉES, dans leur ordre ;
///  • l'entrée est AJOUTÉE si son contenu est nouveau ;
///  • l'entrée est IGNORÉE si un texte identique est déjà conservé
///    (« sans duplication inutile »).
///
///  Aucune entrée n'est jamais retirée : il n'existe ici ni plafond, ni purge,
///  ni expiration. Ce module ne détruit rien.
/// ─────────────────────────────────────────────────────────────────────────
ResultatPreservation ajouterSansEcraser(
  List<EntreePreservation> existantes,
  EntreePreservation nouvelle,
) {
  for (final EntreePreservation e in existantes) {
    if (e.empreinte == nouvelle.empreinte) {
      return ResultatPreservation(
        entrees: List<EntreePreservation>.unmodifiable(existantes),
        ajoutee: false,
      );
    }
  }
  return ResultatPreservation(
    entrees: List<EntreePreservation>.unmodifiable(
      <EntreePreservation>[...existantes, nouvelle],
    ),
    ajoutee: true,
  );
}

/// Décode le contenu persisté d'une clé de préservation.
///
/// Trois formes sont acceptées, sans jamais rien détruire :
///   1. une LISTE d'entrées (forme courante) ;
///   2. un TEXTE brut non-JSON — c'est la forme écrite par la première version
///      de la correction, qui stockait directement le blob fautif. Il est
///      converti en UNE entrée : la valeur d'origine est donc conservée ;
///   3. un OBJET unique — même traitement que (2).
///
/// Rend `null` si le champ est absent ou vide (aucun incident connu).
List<EntreePreservation>? decoderPreservation(String? brut, String origine) {
  if (brut == null || brut.isEmpty) return null;

  Object? decode;
  try {
    decode = json.decode(brut);
  } catch (_) {
    // Forme (2) : texte brut. Ce n'est pas une anomalie à signaler — c'est
    // simplement une forme historique qu'il faut reprendre sans la perdre.
    return <EntreePreservation>[
      EntreePreservation.creer(texte: brut, origine: origine, motif: ''),
    ];
  }

  if (decode is List) {
    // Forme (1). Chaque entrée est lue ISOLÉMENT : une entrée illisible ne
    // fait pas perdre les autres.
    final List<EntreePreservation> out = <EntreePreservation>[];
    for (final Object? item in decode) {
      final EntreePreservation? e = EntreePreservation.depuisJson(item);
      if (e == null) {
        // Une entrée sans texte exploitable est ÉCARTÉE SEULE. On en garde
        // toutefois la trace brute sous forme de témoin textuel, pour ne pas
        // la perdre : c'est une donnée d'incident.
        out.add(EntreePreservation.creer(
          texte: json.encode(item),
          origine: origine,
          motif: 'entrée de préservation illisible — contenu brut conservé',
        ));
        continue;
      }
      out.add(e);
    }
    return out;
  }

  if (decode is Map) {
    // Forme (3) : objet unique (y compris la forme d'une entrée isolée).
    final EntreePreservation? e = EntreePreservation.depuisJson(decode);
    if (e != null) return <EntreePreservation>[e];
    return <EntreePreservation>[
      EntreePreservation.creer(
        texte: brut,
        origine: origine,
        motif: 'objet de préservation d\'une autre forme — conservé tel quel',
      ),
    ];
  }

  // Forme non prévue (nombre, booléen…) : on conserve le texte brut plutôt
  // que de le perdre.
  return <EntreePreservation>[
    EntreePreservation.creer(
      texte: brut,
      origine: origine,
      motif: 'forme de préservation non prévue (${decode.runtimeType})',
    ),
  ];
}

/// Encode une liste d'entrées pour la persistance.
String encoderPreservation(List<EntreePreservation> entrees) =>
    json.encode(entrees.map((EntreePreservation e) => e.toJson()).toList());
