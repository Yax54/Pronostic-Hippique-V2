import re,sys
p='/home/user/flutter_app/lib/utils/probabilites_marche.dart'
s=open(p,encoding='utf-8').read()
old=s[s.index("/// Libellé d'une probabilité implicite exprimée en POURCENTAGE."):s.index("/// Mention à afficher près de toute probabilité issue de ce fichier.")]
new='''/// Libellé d'une probabilité implicite, donnée en FRACTION (0 à 1).
///
/// `null` → « probabilité inconnue ». Sous 1 %, « < 1 % » : un arrondi à
/// « 0 % » dirait à tort que l'événement est impossible.
String libelleProbabiliteMarche(double? fraction) {
  if (fraction == null || fraction.isNaN || fraction < 0 || fraction > 1) {
    return 'probabilité inconnue';
  }
  final pct = fraction * 100.0;
  if (pct < 1.0) return 'marché < 1 %';
  if (pct < 10.0) {
    return 'marché ≈ ${pct.toStringAsFixed(1).replaceAll('.', ',')} %';
  }
  return 'marché ≈ ${pct.toStringAsFixed(0)} %';
}

'''
assert s.count(old)==1
s=s.replace(old,new)
open(p,'w',encoding='utf-8').write(s)
print('OK')
