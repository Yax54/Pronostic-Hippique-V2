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

/// Découpe le TEXTE d'un objet JSON en membres `clé → texte brut de la valeur`.
///
/// Le texte a déjà été accepté par `jsonDecode` : ce lecteur n'a qu'à repérer
/// les frontières. Il rend `null` s'il ne les retrouve pas. Avec [sousCle], il
/// découpe l'objet rangé sous cette clé ; sinon l'objet racine, hors [ignorer].
List<MembreJson>? membresObjetJson(
  String s, {
  String? sousCle,
  Set<String> ignorer = const <String>{},
}) {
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

  try {
    final racine = membres(0);
    if (racine == null) return null;
    if (sousCle == null) {
      return <MembreJson>[
        for (final m in racine)
          if (!ignorer.contains(m.cle))
            MembreJson(m.cle, s.substring(m.debut, m.fin)),
      ];
    }
    final e = racine.lastWhere((m) => m.cle == sousCle);
    final dedans = membres(e.debut);
    if (dedans == null) return null;
    return <MembreJson>[
      for (final m in dedans) MembreJson(m.cle, s.substring(m.debut, m.fin)),
    ];
  } catch (_) {
    return null;
  }
}

