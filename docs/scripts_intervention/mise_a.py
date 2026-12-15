import sys
p='/home/user/flutter_app/lib/widgets/bet_bottom_sheet.dart'
s=open(p,encoding='utf-8').read(); ops=[]
def sub(old,new,n=1):
    global s
    c=s.count(old); ops.append((old[:60].replace('\n',' '),c,n))
    if c!=n: return False
    s=s.replace(old,new); return True
ok=True
ok&=sub("""      // Mise conseillée selon le score IA du favori
      if (_chevalSelectionne != null) {
        final score = _chevalSelectionne!.scoreIA;
        if (score >= 80) {
          _mise = 20.0;
        } else if (score >= 65) {
          _mise = 10.0;
        }
        else if (score >= 50) {
          _mise = 5.0;
        }
        else {
          _mise = 2.0;
        }
      }
    } catch (e) {
      debugPrint('[BetSheet] initState erreur : $e');
      _mise = 5.0;
      _typePariIndex = 0;
""","""      // ★ É10 renforcée — PLUS DE MISE PRÉSÉLECTIONNÉE PAR LE SCORE IA
      //   (décision de l'utilisateur). Avant : 20 € si score ≥ 80, 10 € si
      //   ≥ 65, 5 € si ≥ 50, sinon 2 €. Un score n'est pas une probabilité de
      //   gain et rien à l'écran n'annonçait ce barème. La mise de départ est
      //   désormais la valeur initiale du champ `_mise`, la même pour tous
      //   les chevaux ; le parieur la choisit ensuite lui-même (montants
      //   rapides ou saisie libre). Aucun nouveau barème n'est introduit, et
      //   la règle « une mise par composante » du Gagnant+Placé est intacte.
    } catch (e) {
      debugPrint('[BetSheet] initState erreur : $e');
      _typePariIndex = 0;
""")
ok&=sub("//   • Mise conseillée par l'IA selon le niveau de confiance\n",
        "//   • Mise choisie par le parieur (plus de mise présélectionnée par le score IA)\n")
for o in ops: print(('OK ' if o[1]==o[2] else 'KO ')+f"{o[1]}/{o[2]}  {o[0]}")
if not ok: print('AUCUNE ÉCRITURE'); sys.exit(1)
open(p,'w',encoding='utf-8').write(s); print('ÉCRIT')
