import sys, io
F='lib/models/zt_models.dart'
s=io.open(F,encoding='utf-8').read()
o=s
def ancre(nom,texte):
    n=s.count(texte)
    if n!=1:
        print('ANCRE NON UNIQUE [%s] : %d'%(nom,n)); sys.exit(1)
    return texte

# 1. Constante de bascule + explication, avant le parseur
a=ancre('parseur',"""  // ── Parseur musique unifié ─────────────────────────────────────────
  // ★ v9.92 : distinguer non-partant (0) des vrais abandons (A/D/B)""")
s=s.replace(a,"""  // ══════════════════════════════════════════════════════════════════
  //  ★ ARB-A7 (14/12/2026) — LECTURE DE LA MUSIQUE, VARIANTE V-M3.
  //
  //  DÉFAUT MESURÉ DANS LE PARSEUR HISTORIQUE
  //  ────────────────────────────────────────
  //  Le jeton `0` — « arrivé au-delà de la 9ᵉ place » au sens PMU — était
  //  traduit en `position: 99, estNonPartant: true`. Or `scoreForme` fait
  //  `if (s.estNonPartant) continue;` : une course RÉELLEMENT COURUE et
  //  PERDUE était donc **exclue silencieusement** de la note de forme, comme
  //  si le cheval n'avait pas participé. Le cheval était récompensé pour
  //  avoir mal couru — l'inverse de ce que le critère doit mesurer.
  //
  //  Les suffixes d'obstacle `s`, `c`, `o` n'étaient pas lus non plus :
  //  `3s` (3ᵉ sur les haies) ne produisait aucun jeton en Steeple.
  //
  //  CORRECTION (V-M3)
  //  ─────────────────
  //  · `0` → position 10, **performance réelle** (`estNonPartant: false`) ;
  //  · suffixes `s`, `c`, `o` lus, comme `a`/`m`/`h`/`p` ;
  //  · `T`, `R` (tombé, rétrogradé) comptés comme incidents, comme A/D/B ;
  //  · les parenthèses d'année restent ignorées.
  //
  //  ⚠️ La position 10 est une CATÉGORIE, pas une dixième place exacte : le
  //     PMU ne publie pas le rang au-delà de 9. Le contrat de points
  //     (`pos > 8 → 6 pts`) est inchangé : la valeur numérique exacte n'a
  //     aucun effet sur la note.
  //
  //  ⚠️ BASCULE À `false` : AUCUN score historique n'est modifié. Activer
  //     consiste à passer ce drapeau à `true` dans un commit dédié, avec
  //     sauvegarde et date dans la documentation. Aucune réécriture
  //     rétroactive : les notes déjà enregistrées gardent leur valeur.
  // ══════════════════════════════════════════════════════════════════
  static const bool kArbA7MusiqueVM3 = false;

  // ── Parseur musique unifié ─────────────────────────────────────────
  // ★ v9.92 : distinguer non-partant (0) des vrais abandons (A/D/B)
  // ★ ARB-A7 : sous `kArbA7MusiqueVM3`, `0` redevient une PERFORMANCE.""",1)

# 2. Regex : ajouter s/c/o quand VM3 actif
a=ancre('regex',"""    final tokenRegex = RegExp(
      r'(\\()|(\\))|([Aa][amhp])|([Dd][abmhp])|([Bb][amhp])|(0[amhp])|(1\\d[amhp]|[2-9]\\d[amhp]|[1-9][amhp])',
      caseSensitive: true,
    );""")
s=s.replace(a,"""    // ★ ARB-A7 : la classe de suffixe devient `[amhp]` ou `[amhp sco]` selon
    //   la bascule. `T` et `R` rejoignent les incidents (`A`, `D`, `B`).
    final String suff = kArbA7MusiqueVM3 ? '[amhpsco]' : '[amhp]';
    final String incidents =
        kArbA7MusiqueVM3 ? '([AaTtRr]$suff)|([Dd]$suff)|([Bb]$suff)' : '([Aa]$suff)|([Dd]$suff)|([Bb]$suff)';
    final tokenRegex = RegExp(
      '(\\\\()|(\\\\))|$incidents|(0$suff)|(1\\\\d$suff|[2-9]\\\\d$suff|[1-9]$suff)',
      caseSensitive: true,
    );""",1)

# 3. Traitement du jeton 0
a=ancre('jeton0',"""      if (m.group(6) != null) {
        // Non-partant : zéro pénalité (retrait admin, pas une contre-perf)
        result.add((position: 99, estPenalite: false, estNonPartant: true));
      } else if (m.group(3) != null ||
          m.group(4) != null ||
          m.group(5) != null) {""")
s=s.replace(a,"""      if (m.group(6) != null) {
        // ★ ARB-A7 — `0` = arrivé AU-DELÀ DE LA 9ᵉ PLACE : une course réellement
        //   courue et perdue, donc une PERFORMANCE, pas un non-partant.
        //   L'ancienne lecture l'excluait de `scoreForme` : défaut corrigé.
        //   ⚠️ 10 est une CATÉGORIE (le PMU ne publie pas le rang au-delà de 9),
        //      et `pos > 8 → 6 pts` : la valeur exacte est sans effet.
        if (kArbA7MusiqueVM3) {
          result.add((position: 10, estPenalite: false, estNonPartant: false));
        } else {
          // Lecture historique CONSERVÉE tant que la bascule est à `false`.
          result.add((position: 99, estPenalite: false, estNonPartant: false));
        }
      } else if (m.group(3) != null ||
          m.group(4) != null ||
          m.group(5) != null) {""",1)

# 4. positionsMusiqueVariante exposée publiquement pour le test de conformité
a2=ancre('public',"""  // ── Score forme 0-100 ─────────────────────────────────────────────""")
s=s.replace(a2,"""  /// ★ ARB-A7 — positions seules, pour la vérification de conformité avec la
  /// variante isolée de Fable (`positionsMusiqueVariante`, VM-07 à VM-10).
  /// Rend les positions dans l'ordre de lecture ; les incidents valent 99.
  static List<int> positionsMusiquePourControle(String musique) {
    return _parserMusique(musique).map((e) => e.position).toList();
  }

  // ── Score forme 0-100 ─────────────────────────────────────────────""",1)

io.open(F,'w',encoding='utf-8').write(s)
print('OK delta=%+d'%(len(s)-len(o)))
