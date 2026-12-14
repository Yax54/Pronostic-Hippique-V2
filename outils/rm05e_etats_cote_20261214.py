import io, sys
p='lib/models/zt_models.dart'
s=io.open(p,encoding='utf-8').read()

# --- 1. Champs additifs, apres `final String cote;`
a1="  final String cote;\n"
b1=("  final String cote;\n"
   "  // ★ RM-05-a1 (14/12/2026) — IDENTIFICATION DE L'ÉTAT DE LA COTE.\n"
   "  //\n"
   "  //   DÉFAUT MESURÉ : `cote == ''` signifie indifféremment « le PMU n'a rien\n"
   "  //   publié », « la donnée n'avait pas d'horodatage exploitable », « la\n"
   "  //   donnée était temporellement inadmissible » ou « le champ était\n"
   "  //   réellement vide ». `_scoreCote` rend 50,0 dans tous ces cas, ce qui est\n"
   "  //   le contrat historique et N'EST PAS modifié. Mais un diagnostic ou une\n"
   "  //   expérimentation ne pouvait pas distinguer une absence d'une exclusion :\n"
   "  //   il aurait compté « cote manquante » là où la cote existait et avait été\n"
   "  //   écartée par une borne temporelle.\n"
   "  //\n"
   "  //   Ces deux champs sont ADDITIFS : aucun consommateur existant ne les lit,\n"
   "  //   aucune formule ne les utilise. `cote` garde exactement son rôle.\n"
   "  final AdmissibiliteCote? coteAdmissibilite;\n"
   "  final ProvenanceCote? coteProvenance;\n")
if s.count(a1)!=1: sys.exit("ANCRE 1 : %d"%s.count(a1))
s=s.replace(a1,b1,1)

# --- 2. Constructeur : parametres optionnels nommes
a2="    required this.cote,\n    required this.ageSexe,\n"
b2=("    required this.cote,\n"
    "    this.coteAdmissibilite, // ★ RM-05-a1 : état observable de la cote\n"
    "    this.coteProvenance,    // ★ RM-05-a1 : directe ou référence\n"
    "    required this.ageSexe,\n")
if s.count(a2)!=1: sys.exit("ANCRE 2 : %d"%s.count(a2))
s=s.replace(a2,b2,1)

# --- 3. Import du module d'admissibilite : le fichier n'en a AUCUN.
a3="// dart:math non utilisé directement dans ce fichier\n"
b3=("// ★ RM-05-a1 (14/12/2026) — Import ADDITIF : les verdicts de cote.\n"
    "//   Ce fichier n'importait rien. Le module d'admissibilité n'importe que\n"
    "//   `dart:core` : aucune dépendance nouvelle n'entre dans la chaîne de\n"
    "//   `ZtPartant` (les modèles ne tirent donc pas le service par ricochet).\n"
    "import '../services/admissibilite_cote_pmu.dart'\n"
    "    show AdmissibiliteCote, ProvenanceCote;\n"
    "\n"
    "// dart:math non utilisé directement dans ce fichier\n")
if s.count(a3)!=1: sys.exit("ANCRE 3 : %d"%s.count(a3))
s=s.replace(a3,b3,1)

io.open(p,'w',encoding='utf-8').write(s)
print("OK zt_models")
