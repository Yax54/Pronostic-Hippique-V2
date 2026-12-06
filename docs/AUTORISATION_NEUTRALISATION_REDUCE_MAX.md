# AUTORISATION HISTORIQUE — NEUTRALISATION DU `reduce(MAX)` (LOT B-4.5)

**Statut du présent document** : pièce de traçabilité. Il **consigne** une autorisation
existant **hors dépôt** et la rattache aux commits qui l'ont appliquée.
Il ne modifie **aucun** écran, **aucun** test, **aucune** empreinte.

---

## 1. Nature de la décision

La neutralisation du `reduce(MAX)` dans les deux écrans de paris n'a **pas** été une
initiative d'implémentation : elle a été **prescrite par une décision utilisateur**
prise le **22 novembre 2026**, avant le branchement effectif du moteur B-3.

> **Principe validé, cité tel que déclaré** : le gain doit correspondre au **pari
> réellement joué**, jamais au seul **dividende le plus élevé**.

⚠️ Une justification technique trouvée dans le code **ne constitue pas** une preuve
d'autorisation. C'est précisément pourquoi cette pièce existe : elle rattache la
décision à son **origine**, non à ses effets.

---

## 2. Chronologie — déclarée et mesurée

| Moment | Source | Contenu |
|---|---|---|
| 2026-11-22 **07:50 UTC** | `[DÉCLARÉ]` — échange du 22/11/2026 | Proposition de neutralisation du `reduce(MAX)` lors du branchement du moteur B-3 |
| 2026-11-22 **07:53 UTC** | `[DÉCLARÉ]` — échange du 22/11/2026 | **Consigne utilisateur confirmant la neutralisation avant branchement effectif**, sans modification pendant B-4.1 |
| 2026-11-22 **11:57 UTC** | `[DÉCLARÉ]` — échange du 22/11/2026 | Compte rendu du commit B-4.5 `a18d545` confirmant la **suppression dans les deux écrans** |

### Contrôle de cohérence avec les horodatages de commit `[MESURÉ]`

| Commit | Horodatage UTC mesuré | Rôle |
|---|---|---|
| `6fb0e2c` | 2026-11-21 **21:43:20Z** | Lot B-3 — moteur pur de résolution des gains PMU |
| — | 2026-11-22 **07:50** / **07:53** | **Décision** (hors dépôt) |
| `dd9538a` | 2026-11-22 **08:15:43Z** | B-4.1 — couche de passage pure API → moteur B-3 |
| `fc8a3d1` | 2026-11-22 **08:46:45Z** | B-4.2 |
| `b4e2394` | 2026-11-22 **09:19:50Z** | B-4.3 |
| `2695c5f` | 2026-11-22 **10:30:56Z** | B-4.4 — parent de `a18d545` |
| `a18d545` | 2026-11-22 **11:47:06Z** | **B-4.5 — `reduce(MAX)` neutralisé** |
| `a54d9af` | 2026-11-22 **12:18:36Z** | B-4.5 — tests de comportement |
| `df929a9` | 2026-11-22 **12:50:24Z** | B-4.5 — protection Gagnant+Place |

`[DÉRIVÉ]` — Les trois horodatages déclarés s'insèrent **sans contradiction** dans la
chronologie mesurée :

- **07:50** et **07:53** se situent **après** la livraison de B-3 (`21:43:20Z` la veille)
  et **avant** `dd9538a` (`08:15:43Z`). La consigne « neutraliser, mais ne rien modifier
  pendant B-4.1 » est donc matériellement compatible : la décision **précède** B-4.1 et
  B-4.5 l'applique.
- **11:57** se situe **10 minutes après** `a18d545` (`11:47:06Z`) : le compte rendu
  porte bien sur un commit déjà créé.

`[NON MESURABLE]` — Les trois horodatages de la conversation ne sont **pas** vérifiables
depuis le dépôt : ils proviennent d'échanges non versionnés. Ils sont consignés comme
`[DÉCLARÉ]`, jamais comme mesurés.

---

## 3. Ce que la décision a produit

### État antérieur — au parent `2695c5f` `[MESURÉ]`

Les deux écrans portaient le **même** code :

```dart
final matching = rapports.where((r) => codesPmu.contains(r.typePari)).toList();
final meilleur = matching.reduce((a, b) => a.dividende > b.dividende ? a : b);
```

suivi de `dividendePmuReel: meilleur.dividende` / `dividende: meilleur.dividende`
et de `provider.enregistrerDividendePmu(...)`.

### État postérieur — `a18d545` puis HEAD `[MESURÉ]`

- `lib/screens/mes_paris_screen.dart` : le `reduce` sur `dividende` **disparaît** ;
  passage au **verdict officiel** via `getAllPredictionsForCourse`, ce qui remplace
  aussi le `firstWhere` qui ne résolvait qu'un seul pari.
- `lib/screens/paris_detail_screen.dart` : le `reduce` sur `dividende` **disparaît**,
  même verdict officiel.

### Vérification qu'aucun `reduce(MAX)` ne subsiste `[MESURÉ]`

À HEAD, les seules occurrences de `reduce` dans ces deux fichiers sont :

| Fichier | Ligne | Nature |
|---|---|---|
| `mes_paris_screen.dart` | 458 | `partantsIA.reduce((a, b) => a.scoreIA >= b.scoreIA ? a : b)` — **sélection MIN de `scoreIA`**, sans rapport avec un dividende |
| `mes_paris_screen.dart` | 1291-1307 | **commentaire** documentant la suppression |
| `mes_paris_screen.dart` | 2886 | **commentaire** |
| `paris_detail_screen.dart` | 646-650 | **commentaire** documentant la suppression |

⇒ **Aucun `reduce` de type MAX sur un dividende ne subsiste**, ni en code, ni ailleurs.

---

## 4. Décision applicable — à respecter sans exception

1. **Ne modifier aucun des deux écrans.**
2. **Ne jamais réintroduire l'ancien `reduce(MAX)`**, sous aucune forme, dans aucun
   écran, présent ou futur.
3. Toute refonte future de la résolution des gains doit rester fondée sur le **verdict
   officiel** et sur le **pari réellement joué**.

---

## 5. Portée et limites de cette pièce

- Elle **documente** une autorisation ; elle ne la **remplace** pas. La source
  d'origine demeure l'échange du 22 novembre 2026.
- Elle ne modifie **aucun** critère IA, aucun poids, aucun seuil, aucune formule,
  aucun apprentissage, aucun mécanisme transactionnel.
- Elle ne constitue **pas** une modification de code : aucun fichier de `lib/` ni de
  `test/` n'est touché par sa création.

---

## 6. Références

| Objet | Référence |
|---|---|
| Décision | Échange utilisateur du **2026-11-22**, 07:50 / 07:53 / 11:57 UTC `[DÉCLARÉ]` |
| Commit d'application | `a18d54527c7a89cd9103a10127ee2c6957eb0047` — 2026-11-22 11:47:06Z |
| Commits de la même livraison | `a54d9af`, `df929a9` |
| Parent | `2695c5f9410ac5d52937d8e8b0880a7fadcdb178` (B-4.4) |
| Registre du lot | `docs/FEUILLE_DE_ROUTE_GENERALE.md:228` — B-4.5 « TERMINÉ ET VALIDÉ » |
| État initial (instantané racine) | `ddde819` — commit **sans parent** : contient l'état de base, n'introduit rien |
