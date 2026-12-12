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
  for (final m in _reLitteralIdentite.allMatches(texteJson)) {
    final String lit = m.group(1)!;
    final double? d = double.tryParse(lit);
    if (d == null || !d.isFinite || d != d.truncateToDouble()) continue;
    // Hors capacité : refusé de toute façon par [entierIdentiteStrict].
    if (d.abs() >= 9223372036854775808.0) continue;
    final BigInt? exact = _entierExact(lit);
    if (_reEntierPur.hasMatch(lit) && exact != null && exact.bitLength <= 63) {
      continue; // littéral entier dans la capacité : décodé en `int`, exact
    }
    if (exact == null || exact != BigInt.from(d)) return true;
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
