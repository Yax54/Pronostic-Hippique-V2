#!/usr/bin/env python3
"""RM-05b — Propagation de l'instant RÉEL de départ à `_chargerPartants`.

DÉFAUT : `_chargerPartants` recevait `heureDt`, qui vaut `DateTime.now()`
quand `heureDepart` est absent (`ts == 0`). L'heure de départ devient alors
« maintenant », et le verrou T−10 rendrait inadmissible toute cote antérieure
de plus de 10 minutes — une cote parfaitement valide serait écartée du seul
fait de l'absence de l'heure de départ.

CORRECTION : un paramètre nominal `instantDepartReel` porte l'instant RÉEL
(`ts > 0 ? ts : null`). `null` ⇒ le verrou n'est pas prouvable ⇒ verdict
`indetermine`, jamais `exclu`.

Ancres comptées : chaque ancre AVANT doit apparaître EXACTEMENT une fois,
sinon AUCUNE ÉCRITURE.
"""
import sys, io

CIBLE = "/home/user/flutter_app/lib/services/zone_turf_service.dart"

ANCRES = []

# ── 1. Signature de `_chargerPartants`
ANCRES.append((
    "signature _chargerPartants",
    "  static Future<List<ZtPartant>> _chargerPartants(\n"
    "      String dateStr, int numR, int numC, DateTime heureDt,\n"
    "      {String discipline = ''}) async {\n",
    "  static Future<List<ZtPartant>> _chargerPartants(\n"
    "      String dateStr, int numR, int numC, DateTime heureDt,\n"
    "      {String discipline = '',\n"
    "      // ★ RM-05b (14/12/2026) — instant RÉEL du départ, quand la source le\n"
    "      //   publie. `null` = heure de départ INDÉTERMINÉE. ⚠️ Ne pas confondre\n"
    "      //   avec `heureDt`, qui vaut `DateTime.now()` dans ce cas : utiliser\n"
    "      //   `heureDt` comme départ rendrait toute cote de plus de 10 minutes\n"
    "      //   inadmissible, donc écarterait une cote valide par accident.\n"
    "      DateTime? instantDepartReel}) async {\n",
))

# ── 2. Appel depuis `chargerProgramme` : passer l'instant réel
ANCRES.append((
    "appel _chargerPartants (programme)",
    "          final List<ZtPartant> partants =\n"
    "              await _chargerPartants(dateStr, numOfficiel, numOrdre, heureDt,\n"
    "                  discipline: disc);\n",
    "          final List<ZtPartant> partants =\n"
    "              await _chargerPartants(dateStr, numOfficiel, numOrdre, heureDt,\n"
    "                  discipline: disc,\n"
    "                  // ★ RM-05b : `ts > 0 ? ts : null` — l'instant RÉEL, jamais\n"
    "                  //   le substitut `DateTime.now()` de `heureDt`.\n"
    "                  instantDepartReel: ts > 0\n"
    "                      ? DateTime.fromMillisecondsSinceEpoch(ts).toUtc()\n"
    "                      : null);\n",
))

# ── 3. Appel depuis `chargerPartantsCourse`
ANCRES.append((
    "appel _chargerPartants (course)",
    "    final partants =\n"
    "        await _chargerPartants(dateStr, numR, numC, course.heureDateTime,\n"
    "            discipline: course.type);\n",
    "    final partants =\n"
    "        await _chargerPartants(dateStr, numR, numC, course.heureDateTime,\n"
    "            discipline: course.type,\n"
    "            // ★ RM-05b : l'instant publié par la source, ou `null` s'il\n"
    "            //   n'est pas connu. `departEpochMs` est la MÊME valeur que\n"
    "            //   celle écrite par `chargerProgramme` (l. 715).\n"
    "            instantDepartReel: course.departEpochMs != null\n"
    "                ? DateTime.fromMillisecondsSinceEpoch(course.departEpochMs!)\n"
    "                    .toUtc()\n"
    "                : null);\n",
))

# ── 4. Usage dans le contrôle : `heureDt` remplacé par l'instant réel
ANCRES.append((
    "parametre heureDepart du controle",
    "          numeroAttendu: numPartant,\n"
    "          heureDepart: heureDt,\n"
    "          instantDecision: DateTime.now(),\n",
    "          // ⚠️ RM-05b : `instantDepartReel`, JAMAIS `heureDt`. `heureDt`\n"
    "          //   vaut `DateTime.now()` quand la source ne publie pas l'heure\n"
    "          //   de départ ; l'utiliser comme départ ferait passer une cote\n"
    "          //   valide pour postérieure au verrou T−10. `null` rend\n"
    "          //   `indetermine` : aucune conclusion n'est tirée.\n"
    "          numeroAttendu: numPartant,\n"
    "          heureDepart: instantDepartReel,\n"
    "          instantDecision: DateTime.now(),\n",
))


def main():
    src = io.open(CIBLE, encoding="utf-8").read()
    echecs = []
    for nom, avant, _ in ANCRES:
        n = src.count(avant)
        if n != 1:
            echecs.append("  • %-38s : %d occurrence(s), 1 attendue" % (nom, n))
    if echecs:
        sys.stderr.write("AUCUNE ÉCRITURE — ancres non conformes :\n"
                         + "\n".join(echecs) + "\n")
        return 2
    for nom, avant, apres in ANCRES:
        src = src.replace(avant, apres, 1)
        print("  OK  %-38s remplacée (1 occurrence)" % nom)
    if "heureDepart: heureDt," in src:
        sys.stderr.write("AUCUNE ÉCRITURE — résidu `heureDepart: heureDt`\n")
        return 3
    if "departEpochMs" not in src:
        sys.stderr.write("AUCUNE ÉCRITURE — `departEpochMs` introuvable\n")
        return 3
    io.open(CIBLE, "w", encoding="utf-8").write(src)
    print("ÉCRITURE EFFECTUÉE : %s" % CIBLE)
    return 0


if __name__ == "__main__":
    sys.exit(main())
