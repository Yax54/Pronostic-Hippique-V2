#!/usr/bin/env python3
"""Exécute un script de recherche d'origine (outils/recherche_math/*.py) SANS LE MODIFIER,
sur une autre racine de corpus.  Usage : f_run.py RACINE script.py [arguments]
La seule transformation est le remplacement de la racine du corpus dans le texte du script."""
import sys
racine, script = sys.argv[1], sys.argv[2]
src = open(script).read().replace("/home/user/recherche_math/corpus", racine)
sys.argv = [script] + sys.argv[3:]
exec(compile(src, script, "exec"), {"__name__": "__main__"})
