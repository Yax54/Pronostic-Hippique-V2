#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""
Intervention corrective RM-02 — exclusion à tort de Caen et du Croisé-Laroche.
Méthode : ancres comptées. Si une ancre n'est pas trouvée EXACTEMENT une fois,
AUCUNE ÉCRITURE n'est effectuée sur le fichier.
Périmètre : liste noire `foreignTracks` de `_estHippodromeFrancais` uniquement.
Aucun autre mécanisme n'est touché (poids, seuils, apprentissage, calibration).
"""
import sys, io, os

CIBLE = "/home/user/flutter_app/lib/services/zone_turf_service.dart"

# --- Ancre 1 : retrait des deux entrées Croisé-Laroche -----------------------
ANCRE_1_AVANT = """    const foreignTracks = [
      'CROISE LAROCHE', // Belgique
      'LE CROISE', // Belgique
      'PALERMO', // Argentine (Buenos Aires)"""

ANCRE_1_APRES = """    // ★ RM-02 (13/12/2026) : `CROISE LAROCHE` et `LE CROISE` RETIRÉS de la
    //   liste noire. Le PMU déclare `pays.code = FRA` (FRANCE) pour les 7
    //   réunions du Croisé-Laroche mesurées dans le corpus de recherche : cet
    //   hippodrome du Nord est français. L'écarter supprimait 54 courses
    //   réellement programmées. Preuve : docs/RECHERCHE_MATHEMATIQUE_CHANTIER56.md §14 (RM-02).
    const foreignTracks = [
      'PALERMO', // Argentine (Buenos Aires)"""

# --- Ancre 2 : retrait de CAEN ----------------------------------------------
ANCRE_2_AVANT = """      'CAEN', // Déjà France mais au cas où
"""

ANCRE_2_APRES = """      // ★ RM-02 : `CAEN` RETIRÉ — le PMU déclare `pays.code = FRA` pour ses
      //   3 réunions (26 courses) du corpus. Hippodrome français.
"""


def main():
    if not os.path.isfile(CIBLE):
        print("AUCUNE ÉCRITURE : fichier cible absent")
        return 1
    with io.open(CIBLE, "r", encoding="utf-8") as f:
        src = f.read()

    controles = [
        ("ancre 1 (liste Croisé-Laroche)", ANCRE_1_AVANT, ANCRE_1_APRES),
        ("ancre 2 (entrée CAEN)", ANCRE_2_AVANT, ANCRE_2_APRES),
    ]

    # Contrôle préalable : chaque ancre doit apparaître exactement une fois.
    for nom, avant, _ in controles:
        n = src.count(avant)
        print(f"[contrôle] {nom} : {n} occurrence(s)")
        if n != 1:
            print("AUCUNE ÉCRITURE : une ancre n'est pas présente exactement une fois.")
            return 1

    out = src
    for nom, avant, apres in controles:
        out = out.replace(avant, apres, 1)
        print(f"[écrit] {nom}")

    # Garde-fou : les deux libellés ne doivent plus figurer comme entrées actives.
    for interdit in ("'CROISE LAROCHE',", "'LE CROISE',", "'CAEN',"):
        if interdit in out:
            print(f"AUCUNE ÉCRITURE : l'entrée {interdit} subsiste.")
            return 1

    if out == src:
        print("AUCUNE ÉCRITURE : aucune modification.")
        return 1

    with io.open(CIBLE, "w", encoding="utf-8") as f:
        f.write(out)
    print("ÉCRITURE EFFECTUÉE")
    return 0


if __name__ == "__main__":
    sys.exit(main())
