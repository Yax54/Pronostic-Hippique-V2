// ═══════════════════════════════════════════════════════════════════════════
//  LECTURE DE LA MUSIQUE v9.92 — RÉFÉRENCE EXPÉRIMENTALE HISTORIQUE FIGÉE
//
//  Rôle : conserver, À L'IDENTIQUE, la lecture de musique qui avait cours
//  avant la correction V-M3, pour que les mesures scientifiques déjà réalisées
//  restent reproductibles et comparables.
//
//  ⚠️ ISOLEMENT — CE MODULE N'EST JAMAIS CONSULTÉ PAR LA PRODUCTION
//  ────────────────────────────────────────────────────────────────────────
//  · Aucun fichier de `lib/` hors ce module n'importe ce fichier ni ne nomme
//    ses symboles. Le seul consommateur autorisé est le TEST
//    `test/arb_a7_musique_vm3_test.dart` (garde A7-5), plus le Laboratoire
//    lorsqu'il rejoue explicitement l'ancienne lecture pour mesurer un écart.
//  · Aucune fonction de ce fichier n'intervient dans un verdict, une
//    recommandation, une pondération, un seuil ou l'apprentissage.
//  · Un booléen dormant en production a été SUPPRIMÉ (ARB-A7) : la variante
//    historique vit ici, pas dans un drapeau de `ZtPartant`.
//
//  CE QUE DIT LA LECTURE v9.92 (et qui diffère de V-M3)
//  ────────────────────────────────────────────────────
//    · seuls les suffixes `a`, `m`, `h`, `p` sont reconnus — `3s` (3ᵉ sur les
//      haies) ne produit AUCUN jeton, donc les courses d'obstacle sont
//      partiellement illisibles ;
//    · le jeton `0` (« arrivé au-delà de la 9ᵉ place ») est traduit en
//      `position 99` NON-PARTANT, donc ensuite EXCLU de `scoreForme` : une
//      course réellement courue et perdue était effacée de la note ;
//    · seuls `A`, `D`, `B` sont des incidents ; `T` (tombé) et `R`
//      (rétrogradé) ne sont pas vus.
//
//  C'est précisément le comportement que V-M3 corrige. Le conserver ici, figé
//  et isolé, permet de démontrer l'écart sans réintroduire de double chemin en
//  production.
// ═══════════════════════════════════════════════════════════════════════════

/// Une sortie de musique lue à la manière v9.92.
typedef SortieMusiqueV992 = ({int position, bool estPenalite, bool estNonPartant});

/// Lecture v9.92 — RÉFÉRENCE HISTORIQUE FIGÉE, lecture d'une musique.
///
/// [musique] chaîne PMU telle que publiée (ex. `1a0a3s(25)2m`).
/// Rend les sorties dans l'ordre de lecture. Les parenthèses d'année sont
/// ignorées, comme dans les deux lectures.
List<SortieMusiqueV992> lireMusiqueV992(String musique) {
  if (musique.isEmpty) return <SortieMusiqueV992>[];
  const String suff = '[amhp]';
  const String incidents = '([Aa]$suff)|([Dd]$suff)|([Bb]$suff)';
  final RegExp tokenRegex = RegExp(
    '(\\()|(\\))|$incidents|(0$suff)|(1\\d$suff|[2-9]\\d$suff|[1-9]$suff)',
    caseSensitive: true,
  );
  bool inParentheses = false;
  final List<SortieMusiqueV992> result = <SortieMusiqueV992>[];
  for (final RegExpMatch m in tokenRegex.allMatches(musique)) {
    if (m.group(1) != null) {
      inParentheses = true;
      continue;
    }
    if (m.group(2) != null) {
      inParentheses = false;
      continue;
    }
    if (inParentheses) continue;
    if (m.group(6) != null) {
      // v9.92 : `0` = non-partant, donc EXCLU de `scoreForme` plus tard.
      result.add((position: 99, estPenalite: false, estNonPartant: true));
    } else if (m.group(3) != null || m.group(4) != null || m.group(5) != null) {
      result.add((position: 99, estPenalite: true, estNonPartant: false));
    } else if (m.group(7) != null) {
      final String raw = m.group(7)!;
      final int pos = int.tryParse(raw.substring(0, raw.length - 1)) ?? 99;
      result.add((position: pos, estPenalite: false, estNonPartant: false));
    }
  }
  return result;
}

/// Positions seules de la lecture v9.92 (incidents = 99).
///
/// C'est l'équivalent historique de `ZtPartant.positionsMusiquePourControle`,
/// utilisé pour comparer les deux lectures dans un cadre expérimental.
List<int> positionsMusiqueV992(String musique) {
  return lireMusiqueV992(musique).map((SortieMusiqueV992 e) => e.position).toList();
}
