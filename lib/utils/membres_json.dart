// ═══════════════════════════════════════════════════════════════════════════
//  MEMBRES JSON — découpage d'un objet en textes bruts (É10 renforcée, PC-01)
// ═══════════════════════════════════════════════════════════════════════════
//
//  Les stockages L0 et L1 réécrivent un mois entier à chaque ajout. Pour qu'une
//  entrée non comprise ne soit ni perdue ni altérée (E10-13, NA-05), son TEXTE
//  d'origine doit pouvoir être recopié tel quel. Un aller-retour
//  décodage/encodage ne le garantit pas (un nombre trop précis est arrondi).

import 'dart:convert';

class MembreJson {
  final String cle;

  /// Texte brut de la valeur, tel qu'il figure dans la source.
  final String texte;
  const MembreJson(this.cle, this.texte);
}

/// Lecteur de frontières : le texte a déjà été accepté par `jsonDecode`.
class _Lecteur {
  _Lecteur(this.s);
  final String s;

  int blancs(int i) {
    while (i < s.length) {
      final c = s.codeUnitAt(i);
      if (c != 0x20 && c != 0x0A && c != 0x0D && c != 0x09) break;
      i++;
    }
    return i;
  }

  int finChaine(int i) {
    i++;
    while (i < s.length) {
      final c = s.codeUnitAt(i);
      if (c == 0x5C) {
        i += 2;
        continue;
      }
      if (c == 0x22) return i + 1;
      i++;
    }
    return -1;
  }

  int finValeur(int i) {
    if (i >= s.length) return -1;
    final c = s.codeUnitAt(i);
    if (c == 0x22) return finChaine(i);
    if (c == 0x7B || c == 0x5B) {
      var n = 0;
      while (i < s.length) {
        final d = s.codeUnitAt(i);
        if (d == 0x22) {
          i = finChaine(i);
          if (i < 0) return -1;
          continue;
        }
        if (d == 0x7B || d == 0x5B) n++;
        if (d == 0x7D || d == 0x5D) {
          n--;
          if (n == 0) return i + 1;
        }
        i++;
      }
      return -1;
    }
    while (i < s.length) {
      final d = s.codeUnitAt(i);
      if (d == 0x2C || d == 0x7D || d == 0x5D || d == 0x20 || d == 0x0A ||
          d == 0x0D || d == 0x09) {
        break;
      }
      i++;
    }
    return i;
  }

  List<({String cle, int debut, int fin})>? membres(int i) {
    i = blancs(i);
    if (i >= s.length || s.codeUnitAt(i) != 0x7B) return null;
    final out = <({String cle, int debut, int fin})>[];
    i = blancs(i + 1);
    if (i < s.length && s.codeUnitAt(i) == 0x7D) return out;
    while (i < s.length) {
      if (s.codeUnitAt(i) != 0x22) return null;
      final fk = finChaine(i);
      if (fk < 0) return null;
      // La clé est DÉCODÉE : « r\u0065union » et « reunion » sont la même clé.
      final Object? cle = jsonDecode(s.substring(i, fk));
      if (cle is! String) return null;
      i = blancs(fk);
      if (i >= s.length || s.codeUnitAt(i) != 0x3A) return null;
      final debut = blancs(i + 1);
      final fin = finValeur(debut);
      if (fin < 0) return null;
      out.add((cle: cle, debut: debut, fin: fin));
      i = blancs(fin);
      if (i >= s.length) return null;
      final c = s.codeUnitAt(i);
      if (c == 0x7D) return out;
      if (c != 0x2C) return null;
      i = blancs(i + 1);
    }
    return null;
  }

  List<({int debut, int fin})>? elements(int i) {
    i = blancs(i);
    if (i >= s.length || s.codeUnitAt(i) != 0x5B) return null;
    final out = <({int debut, int fin})>[];
    i = blancs(i + 1);
    if (i < s.length && s.codeUnitAt(i) == 0x5D) return out;
    while (i < s.length) {
      final fin = finValeur(i);
      if (fin < 0) return null;
      out.add((debut: i, fin: fin));
      i = blancs(fin);
      if (i >= s.length) return null;
      final c = s.codeUnitAt(i);
      if (c == 0x5D) return out;
      if (c != 0x2C) return null;
      i = blancs(i + 1);
    }
    return null;
  }
}

/// Découpe le TEXTE d'un objet JSON en membres `clé → texte brut de la valeur`.
///
/// Le texte a déjà été accepté par `jsonDecode` : ce lecteur n'a qu'à repérer
/// les frontières. Il rend `null` s'il ne les retrouve pas. Avec [sousCle], il
/// découpe l'objet rangé sous cette clé ; sinon l'objet racine, hors [ignorer].
///
/// Une clé RÉPÉTÉE est rendue autant de fois qu'elle figure : c'est à
/// l'appelant de décider, le décodeur standard ne gardant que la dernière.
List<MembreJson>? membresObjetJson(
  String s, {
  String? sousCle,
  Set<String> ignorer = const <String>{},
}) {
  try {
    final l = _Lecteur(s);
    final racine = l.membres(0);
    if (racine == null) return null;
    if (sousCle == null) {
      return <MembreJson>[
        for (final m in racine)
          if (!ignorer.contains(m.cle))
            MembreJson(m.cle, s.substring(m.debut, m.fin)),
      ];
    }
    final e = racine.lastWhere((m) => m.cle == sousCle);
    final dedans = l.membres(e.debut);
    if (dedans == null) return null;
    return <MembreJson>[
      for (final m in dedans) MembreJson(m.cle, s.substring(m.debut, m.fin)),
    ];
  } catch (_) {
    return null;
  }
}

/// Textes bruts des éléments du tableau rangé sous [sousCle] à la racine de
/// [s], ou `null` si ce tableau n'est pas retrouvé.
List<String>? elementsTableauJson(String s, {required String sousCle}) {
  try {
    final l = _Lecteur(s);
    final racine = l.membres(0);
    if (racine == null) return null;
    final e = racine.lastWhere((m) => m.cle == sousCle);
    final dedans = l.elements(e.debut);
    if (dedans == null) return null;
    return <String>[for (final x in dedans) s.substring(x.debut, x.fin)];
  } catch (_) {
    return null;
  }
}

/// `true` si la racine de [s] ne porte QUE les clés [attendues], chacune une
/// fois au plus, et toutes les [obligatoires]. Une racine qui porte autre
/// chose n'est pas comprise en entier : la réécrire en effacerait une partie.
bool racineJsonConforme(
  String s, {
  required Set<String> attendues,
  Set<String> obligatoires = const <String>{},
}) {
  final racine = membresObjetJson(s);
  if (racine == null) return false;
  final vues = <String>{};
  for (final m in racine) {
    if (!attendues.contains(m.cle) || !vues.add(m.cle)) return false;
  }
  return vues.containsAll(obligatoires);
}

// ─── Enveloppe d'isolement ──────────────────────────────────────────────────
//
//  Une entrée non servie reste rangée sous sa clé d'origine tant que c'est
//  possible. Quand sa clé doit changer (une entrée légitime prend cette clé,
//  ou l'entrée vient d'une sauvegarde), elle est rangée sous une clé
//  `#isolee…` dans une enveloppe qui garde sa clé d'origine, sa provenance,
//  le motif, et sa valeur d'origine recopiée telle quelle.

class EnveloppeIsolee {
  final String cleOrigine;
  final String provenance;
  final String motif;

  /// Valeur d'origine, texte inchangé.
  final String texteBrut;
  const EnveloppeIsolee({
    required this.cleOrigine,
    required this.provenance,
    required this.motif,
    required this.texteBrut,
  });
}

const String kProvenanceStockageLocal = 'stockage local';
const String kProvenanceSauvegarde = 'sauvegarde';

String enveloppeIsolee({
  required String cleOrigine,
  required String provenance,
  required String motif,
  required String texteBrut,
}) =>
    '{"isolee":1,"cleOrigine":${jsonEncode(cleOrigine)},'
    '"provenance":${jsonEncode(provenance)},"motif":${jsonEncode(motif)},'
    '"valeur":$texteBrut}';

/// Relit une enveloppe écrite par [enveloppeIsolee], ou rend `null`.
EnveloppeIsolee? lireEnveloppeIsolee(String texte) {
  final membres = membresObjetJson(texte);
  if (membres == null) return null;
  String? chaine(String cle) {
    for (final m in membres) {
      if (m.cle != cle) continue;
      try {
        final Object? v = jsonDecode(m.texte);
        return v is String ? v : null;
      } catch (_) {
        return null;
      }
    }
    return null;
  }

  String? valeur;
  var marque = false;
  for (final m in membres) {
    if (m.cle == 'isolee') marque = true;
    if (m.cle == 'valeur') valeur = m.texte;
  }
  final String? cleOrigine = chaine('cleOrigine');
  if (!marque || valeur == null || cleOrigine == null) return null;
  return EnveloppeIsolee(
    cleOrigine: cleOrigine,
    provenance: chaine('provenance') ?? 'inconnue',
    motif: chaine('motif') ?? '',
    texteBrut: valeur,
  );
}
