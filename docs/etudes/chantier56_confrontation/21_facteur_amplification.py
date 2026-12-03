# Derivation du facteur d'amplification sous _normaliserScores
# brut[k] gap delta constant -> score[k] gap ?
# norme[k] = (brut[k]-min)/range*100
# score[k] = norme*rho + brut*(1-rho)
# d(score)/d(brut) = rho*100/range + (1-rho)
for rho,lab in ((0.40,'n<=6'),(0.60,'n<=12'),(0.75,'n>=13')):
    print(f"rho={rho} ({lab})  f(range) = {rho*100:.0f}/range + {1-rho:.2f}")
    for rng in (20,25,26,30,40,50,60,70,80,85,88,90,100,120):
        f = rho*100/rng + (1-rho)
        flag = " <-- dans [1.100 ; 2.125]" if 1.100-1e-9 <= f <= 2.125+1e-9 else ""
        print(f"    range={rng:6.1f}  f={f:8.4f}{flag}")
    print()
print("Domaines de range produisant f dans [1.100 ; 2.125] :")
for rho,lab in ((0.40,'n<=6'),(0.60,'n<=12'),(0.75,'n>=13')):
    # f=1.100 -> range = rho*100/(1.100-(1-rho)) ; f=2.125 -> range = rho*100/(2.125-(1-rho))
    r_hi = rho*100/(1.100-(1-rho))
    r_lo = rho*100/(2.125-(1-rho))
    print(f"  rho={rho}: range de {r_lo:.2f} a {r_hi:.2f}")
