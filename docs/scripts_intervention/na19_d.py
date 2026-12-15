import sys
p = '/home/user/flutter_app/lib/widgets/bet_bottom_sheet.dart'
s = open(p, encoding='utf-8').read()
old = """  ///    Pour eux on délègue à `GainCalculator`, chaîne PMU existante, qui rend
  ///    un gain NET THÉORIQUE explicitement étiqueté comme tel par son
  ///    `probabiliteEstimee` (voir `_probabilitePourType`).
"""
new = """  ///    Pour eux aucun montant n'est rendu ici ; seule la probabilité implicite
  ///    du marché est affichée (voir `_probabiliteMarchePour`, NA-19).
"""
assert s.count(old) == 1
s = s.replace(old, new)
old2 = """      //   de marché. On ne rend donc AUCUN montant, seulement la probabilité
      //   théorique du calculateur PMU existant.
"""
new2 = """      //   de marché. On ne rend donc AUCUN montant.
"""
assert s.count(old2) == 1
s = s.replace(old2, new2)
open(p, 'w', encoding='utf-8').write(s)
print('OK')
