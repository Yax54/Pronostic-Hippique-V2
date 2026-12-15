#!/usr/bin/env python3
"""RM-05 — Admissibilité temporelle de la cote PMU.

Ancres comptées : chaque ancre AVANT doit apparaître EXACTEMENT une fois,
sinon AUCUNE ÉCRITURE n'est effectuée.

Cible : `lib/services/zone_turf_service.dart`, bloc de lecture de la cote
dans `_chargerPartants` (anciennement l. 1675-1683).

DÉFAUT CORRIGÉ : le rapport `dernierRapportDirect` était lu EN PREMIER et
aucun des deux rapports n'était contrôlé en date (`dateRapport`).

CORRECTION : les deux rapports passent par `selectionnerCoteAdmissible`
(bornes : instant de décision + verrou T−10). Aucune cote de substitution :
si aucune n'est admissible, la cote reste VIDE.
"""
import sys, io

CIBLE = "/home/user/flutter_app/lib/services/zone_turf_service.dart"

# ── Ancre 0 : import du module (après le dernier import relatif connu)
A0_AVANT = ("import 'resultat_officiel_repository.dart' show IdentiteCoursePmu;\n")
A0_APRES = ("import 'resultat_officiel_repository.dart' show IdentiteCoursePmu;\n"
            "// ★ RM-05 (14/12/2026) — Additif : admissibilité temporelle de la cote.\n"
            "import 'admissibilite_cote_pmu.dart';\n")

# ── Ancre 1 : le bloc de lecture de la cote
A1_AVANT = """        // Extraire la cote
        double coteVal = 0.0;
        final rapportRef = pm['dernierRapportReference'];
        final rapportDirect = pm['dernierRapportDirect'];
        if (rapportDirect is Map) {
          coteVal = (rapportDirect['rapport'] as num?)?.toDouble() ?? 0.0;
        }
        if (coteVal <= 0 && rapportRef is Map) {
          coteVal = (rapportRef['rapport'] as num?)?.toDouble() ?? 0.0;
        }
"""

A1_APRES = """        // ★ RM-05 (14/12/2026) — ADMISSIBILITÉ TEMPORELLE DE LA COTE.
        //
        //   DÉFAUT MESURÉ : le rapport `dernierRapportDirect` était lu EN
        //   PREMIER et AUCUN des deux rapports n'était contrôlé en date. Or
        //   les deux portent `dateRapport` (epoch ms).
        //     • corpus témoin (captures authentiquement avant-course) :
        //       `dernierRapportDirect` présent chez 689 / 741 partants,
        //       0 / 689 postérieur au départ (médiane −244,4 min) ;
        //     • corpus brut (captures d'après-course) : direct postérieur au
        //       départ chez 31 389 / 31 453 (99,80 %), médiane +1,3 min.
        //   ⇒ Le direct n'est PAS une donnée d'après-course par nature. Le
        //     défaut est l'ABSENCE DE CONTRÔLE, pas la provenance.
        //
        //   CONSÉQUENCE MESURÉE : sur le témoin, la préférence directe
        //   s'écarte de la référence chez 615 / 676 couples comparables
        //   (91,0 %), avec un délai médian de 15,5 min. Les recherches
        //   (Fable 5.2) n'ont travaillé que sur `dernierRapportReference`
        //   (`06_jeu_analyse.py:31`, `coteRef`) : la production ne
        //   consommait donc pas la même cote qu'eux.
        //
        //   ⚠️ CE QUI N'EST PAS TOUCHÉ : acquisition réseau, `PmuParticipant`
        //      (`coteDirect`, `coteAffichee` → affichage temps réel et suivi
        //      toutes les trois minutes), `CoteTrackerService`, instantanés
        //      T0, formule S, β = 1, λ = 0, 18 coefficients, les 19 critères
        //      et leurs poids.
        //
        //   ⚠️ AUCUNE COTE DE SUBSTITUTION : si aucune des deux n'est
        //      admissible, `coteVal` reste 0 et la cote est écrite VIDE —
        //      l'état « donnée indisponible » que `_scoreCote` traite déjà
        //      par sa neutralité documentée (50,0).
        final CoteRetenue coteRetenue = selectionnerCoteAdmissible(
          rapportDirect: pm['dernierRapportDirect'],
          rapportReference: pm['dernierRapportReference'],
          numeroAttendu: numPartant,
          heureDepart: heureDt,
          instantDecision: DateTime.now(),
        );
        final double coteVal = coteRetenue.cote ?? 0.0;
"""

ANCRES = [
    ("import admissibilite_cote_pmu", A0_AVANT, A0_APRES),
    ("lecture de la cote", A1_AVANT, A1_APRES),
]


def main():
    src = io.open(CIBLE, encoding="utf-8").read()
    # Contrôle préalable : TOUTES les ancres doivent être uniques.
    echecs = []
    for nom, avant, _ in ANCRES:
        n = src.count(avant)
        if n != 1:
            echecs.append("  • %-32s : %d occurrence(s), 1 attendue" % (nom, n))
    if echecs:
        sys.stderr.write("AUCUNE ÉCRITURE — ancres non conformes :\n"
                         + "\n".join(echecs) + "\n")
        return 2
    # Écriture.
    for nom, avant, apres in ANCRES:
        src = src.replace(avant, apres, 1)
        print("  OK  %-32s remplacée (1 occurrence)" % nom)
    # Garde-fou final : l'ancien bloc ne doit plus subsister.
    residus = [
        "if (rapportDirect is Map) {",
        "coteVal = (rapportDirect['rapport'] as num?)?.toDouble()",
    ]
    for r in residus:
        if r in src:
            sys.stderr.write("AUCUNE ÉCRITURE — résidu détecté : %s\n" % r)
            return 3
    io.open(CIBLE, "w", encoding="utf-8").write(src)
    print("ÉCRITURE EFFECTUÉE : %s" % CIBLE)
    return 0


if __name__ == "__main__":
    sys.exit(main())
