// ═══════════════════════════════════════════════════════════════════════════
//  ENTIER D'IDENTITÉ — validation stricte partagée (É10 renforcée, PC-01)
// ═══════════════════════════════════════════════════════════════════════════
//
//  Un numéro de réunion ou de course lu depuis un contenu stocké ne doit
//  jamais être tronqué (7.5 → 7) ni saturé (1e20 → 2^63−1) : la conversion
//  fabriquerait l'identité d'une AUTRE course (E10-01, E10-09, E10-11).
//
//  Cette fonction est la seule implémentation de la règle démontrée en
//  E10-01 et E10-01-b. Elle ne s'applique qu'aux champs d'identité.

import 'membres_json.dart';

/// Rend l'entier porté par [brut], ou `null` s'il n'en porte pas un exactement.
///
/// Accepté : un `int` ; un `double` fini, sans partie fractionnaire, dans la
/// capacité d'un entier signé 64 bits (`7.0` vaut 7). Refusé : tout le reste
/// (fraction, non fini, hors capacité, texte, booléen, `null`).
int? entierIdentiteStrict(Object? brut) {
  if (brut is int) return brut;
  if (brut is double) {
    // 2^63 : borne haute EXCLUSIVE, exactement représentable en double.
    const double kLimiteInt = 9223372036854775808.0;
    if (!brut.isFinite ||
        brut != brut.truncateToDouble() ||
        brut < -kLimiteInt ||
        brut >= kLimiteInt) {
      return null;
    }
    return brut.toInt();
  }
  return null;
}

final RegExp _reLitteralIdentite = RegExp(
    r'"(?:reunion|course|numReunion|numCourse)"\s*:\s*'
    r'(-?[0-9]+(?:\.[0-9]+)?(?:[eE][+-]?[0-9]+)?)');

final RegExp _reEntierPur = RegExp(r'^-?[0-9]+$');

const Set<String> _kChampsEntiersIdentite = <String>{
  'reunion',
  'course',
  'numReunion',
  'numCourse',
};

/// `true` si le littéral numérique [lit] n'est PAS un entier exact alors que
/// son décodage en double en est un (`7.0000000000000001` devient `7.0`).
///
/// Une fraction visible (`7.5`), un non-fini ou un hors-capacité rendent
/// `false` : ils sont refusés par [entierIdentiteStrict], pas ici.
bool litteralEntierAltere(String lit) {
  final double? d = double.tryParse(lit);
  if (d == null || !d.isFinite || d != d.truncateToDouble()) return false;
  if (d.abs() >= 9223372036854775808.0) return false;
  BigInt? exact;
  try {
    exact = _entierExact(lit);
  } catch (_) {
    return true; // forme non reconnue : jamais tenue pour exacte
  }
  if (_reEntierPur.hasMatch(lit) && exact != null && exact.bitLength <= 63) {
    return false; // littéral entier dans la capacité : décodé en `int`, exact
  }
  return exact == null || exact != BigInt.from(d);
}

/// `true` si un littéral numérique de [texteJson], hors des chaînes, est
/// altéré au sens de [litteralEntierAltere]. S'applique à une entrée de
/// résultat officiel : numéros d'arrivée, identité, effectifs.
bool nombreAltereDansTexte(String texteJson) {
  final String s = texteJson;
  final int n = s.length;
  var i = 0;
  while (i < n) {
    final int c = s.codeUnitAt(i);
    if (c == 0x22) {
      i++;
      while (i < n) {
        final int d = s.codeUnitAt(i);
        if (d == 0x5C) {
          i += 2;
          continue;
        }
        if (d == 0x22) break;
        i++;
      }
      i++;
      continue;
    }
    if (c == 0x2D || (c >= 0x30 && c <= 0x39)) {
      final int debut = i;
      var simple = true;
      i++;
      while (i < n) {
        final int d = s.codeUnitAt(i);
        if (d >= 0x30 && d <= 0x39) {
          i++;
        } else if (d == 0x2E || d == 0x65 || d == 0x45 || d == 0x2B ||
            d == 0x2D) {
          simple = false;
          i++;
        } else {
          break;
        }
      }
      // Un entier court, sans point ni exposant, ne peut pas être altéré.
      if (simple && i - debut <= 15) continue;
      if (litteralEntierAltere(s.substring(debut, i))) return true;
      continue;
    }
    i++;
  }
  return false;
}

/// Contrôle, sur le TEXTE et avant décodage, les champs d'identité portés à
/// la racine de [texteJson]. Rend le motif du défaut, ou `null`.
///
///   • E10-R1 : un champ de [champsEntiers] dont le littéral est altéré ;
///   • un champ de [champsEntiers] ou de [champsUniques] porté DEUX fois : le
///     décodeur ne garde que le dernier, ce serait choisir à la place de la
///     donnée. L'identité est alors indéterminable.
///
/// Les clés sont comparées une fois décodées (`r\u0065union` est `reunion`).
String? defautIdentiteTexte(
  String texteJson, {
  required Set<String> champsEntiers,
  Set<String> champsUniques = const <String>{},
}) {
  if (_precisionPerdueParMotif(texteJson)) {
    return 'identité : précision perdue avant décodage (E10-R1)';
  }
  final membres = membresObjetJson(texteJson);
  if (membres == null) return null; // pas un objet : refusé par l'appelant
  final vus = <String>{};
  for (final m in membres) {
    final bool entier = champsEntiers.contains(m.cle);
    if (!entier && !champsUniques.contains(m.cle)) continue;
    if (!vus.add(m.cle)) {
      return 'identité ambiguë : champ « ${m.cle} » porté plusieurs fois';
    }
    if (entier && litteralEntierAltere(m.texte)) {
      return 'identité : précision perdue avant décodage (E10-R1)';
    }
  }
  return null;
}

bool _precisionPerdueParMotif(String texteJson) {
  for (final m in _reLitteralIdentite.allMatches(texteJson)) {
    if (litteralEntierAltere(m.group(1)!)) return true;
  }
  return false;
}

/// E10-R1 — `true` si un littéral d'identité de [texteJson] n'est PAS un
/// entier alors que son décodage en double en est un.
///
/// Le décodeur JSON arrondit `7.0000000000000001` à `7.0` AVANT toute
/// validation : une validation après décodage ne peut pas le voir (mesuré,
/// sonde 8). Ce contrôle s'exerce donc sur le TEXTE, avant décodage.
///
/// Il ne refuse que la perte de précision. Une fraction visible (`7.5`), un
/// non-fini ou un hors-capacité sont refusés par [entierIdentiteStrict].
bool identitePrecisionPerdue(String texteJson) {
  if (_precisionPerdueParMotif(texteJson)) return true;
  final membres = membresObjetJson(texteJson);
  if (membres == null) return false;
  for (final m in membres) {
    if (_kChampsEntiersIdentite.contains(m.cle) &&
        litteralEntierAltere(m.texte)) {
      return true;
    }
  }
  return false;
}

/// Valeur entière EXACTE d'un littéral décimal, ou `null` s'il n'est pas entier.
BigInt? _entierExact(String lit) {
  var s = lit;
  var negatif = false;
  if (s.startsWith('-')) {
    negatif = true;
    s = s.substring(1);
  }
  var exposant = 0;
  final int ie = s.indexOf(RegExp('[eE]'));
  if (ie >= 0) {
    final int? e = int.tryParse(s.substring(ie + 1));
    if (e == null || e.abs() > 400) return null;
    exposant = e;
    s = s.substring(0, ie);
  }
  var chiffres = s;
  final int ip = s.indexOf('.');
  if (ip >= 0) {
    chiffres = s.substring(0, ip) + s.substring(ip + 1);
    exposant -= s.length - ip - 1;
  }
  BigInt valeur = BigInt.parse(chiffres);
  if (exposant >= 0) {
    valeur *= BigInt.from(10).pow(exposant);
  } else {
    final BigInt diviseur = BigInt.from(10).pow(-exposant);
    if (valeur.remainder(diviseur) != BigInt.zero) return null;
    valeur ~/= diviseur;
  }
  return negatif ? -valeur : valeur;
}
