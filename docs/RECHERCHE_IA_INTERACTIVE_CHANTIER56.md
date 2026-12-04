# RECHERCHE CIBLÉE — « L'IA INTERACTIVE » : CE QUI EXISTE RÉELLEMENT

**Date** : 4 décembre 2026
**Branche** : `main`
**Nature** : recherche en **lecture seule**. Aucune correction, aucune suppression,
aucune refactorisation, aucune modification de notification.
**Objet** : identifier précisément ce qui produit les notifications que
l'utilisateur associe à une « IA interactive ».

---

## 0. Point de départ, et correction d'une conclusion antérieure

Ma conclusion précédente était : « l'IA interactive n'existe pas dans
l'application », appuyée sur une recherche textuelle de l'expression exacte
« IA interactive » donnant zéro occurrence.

**Cette conclusion était fausse dans sa forme et dangereuse dans son effet.**
Zéro occurrence d'une expression ne démontre rien : une fonctionnalité peut
exister sous un autre nom. L'utilisateur reçoit des notifications : il y a donc
un producteur, un canal et une action. Je les ai remontés.

**Résultat de la recherche : la fonctionnalité existe.** Elle ne s'appelle pas
« IA interactive » ; elle s'appelle **« Conseil IA »** (aussi « Conseils IA »).
Ce document établit la chaîne complète, fichier par fichier, ligne par ligne.

---

## 1. La chaîne réelle, de bout en bout

```
DataRefreshService (rafraîchissement périodique)
        │
        ├─► AlertService.recalculerCoursesConseilIA(reunions)   [home_screen]
        │        → calcule _coursesMatchingConseils selon les critères
        │
        └─► AlertService.verifierNouvellesCoursesConseilIA(reunions)
                 → décide QUOI notifier, déduplique
                 → AlertService._addAlert(AppAlert(type: AlertType.conseilIA))
                 → AlertService._sendNativeNotification(...)
                          │
                          ├─► canal natif Android (notification système)
                          └─► file persistée (relue par un Worker natif)

Utilisateur → notification → ouverture de l'application
        → HomeScreen : bandeau « Conseil IA » (course + TOP3)
        → ConseilsScreen : liste filtrée, réglage des critères
```

---

## 2. Identification précise — producteur

### 2.1 Le type d'alerte

`lib/services/alert_service.dart`

| Élément | Ligne | Contenu |
|---|---|---|
| Énumération | `:90` | `conseilIA,   // ★ v10.23 : cours entrant dans les critères Conseils IA` |
| Libellé | `:105` | `case AlertType.conseilIA: return '🎯 Conseil IA';` |
| Couleur | `:120` | `const Color(0xFF4CAF7D)` (vert) |
| Icône | `:135` | `Icons.stars` |

**Responsabilité** : `AlertType.conseilIA` est un type d'alerte de **première
classe**, au même niveau que les autres alertes de l'application. Ce n'est pas
un cas marginal.

### 2.2 Le calcul des courses concernées

`AlertService.recalculerCoursesConseilIA(List<ZtReunion> reunions)` — `:2957`

Trois états, explicitement codés (`:2986-3022`) :

| État | Condition | Résultat |
|---|---|---|
| **1 — OFF** | `filtresActifs == false` | liste **vide** (aucune alerte) |
| **2 — ON sans critère** | tous les filtres vides et `confMin <= 0` | **toutes** les courses IA |
| **3 — ON avec critères** | au moins un filtre | filtrage |

Critères réellement appliqués (`:3006-3011`), lus depuis `SharedPreferences` :

```dart
conseils_filtres_actifs            (bool, défaut true)
conseils_filtres_types_paris       (List<String>)
conseils_filtres_hippodromes       (List<String>)
conseils_filtres_disciplines       (List<String>)
conseils_filtres_confiance_min     (int, défaut 0)
```

Filtrage (`:3008-3011`) :
- `types.isNotEmpty && !types.contains(typePari)` → exclu ;
- `confMin > 0 && score < confMin` → exclu ; le score lu est
  `c.partantsParRangIA.first.scoreIA` (`:3001-3002`), c'est-à-dire **le score
  IA du premier partant** — donc une information issue des 19 critères ;
- `hippos` / `discs` : exclusion par lieu et discipline.

**Point important** : le « Conseil IA » n'est **pas** un moteur de pronostic
indépendant. Il **sélectionne**, parmi les courses, celles qui satisfont des
critères choisis par l'utilisateur, en s'appuyant sur le **score IA existant**.

### 2.3 La décision de notifier

`AlertService.verifierNouvellesCoursesConseilIA(List<ZtReunion>)` — `:2870`

Garde-fous réels :

| Garde | Ligne | Effet |
|---|---|---|
| `if (_resetEnCours) return;` | `:2871` | pas d'émission pendant une réinitialisation |
| `if (!_config.activerConseilIA) return;` | `:2873` | **interrupteur utilisateur** (défaut `true`, `:352`) |
| `_resetConseilIANotifiesIfNewDay()` | `:2874` | remise à zéro quotidienne de la déduplication |
| `_chargerConseilIANotifies()` | `:2875` | recharge les clés déjà notifiées |
| `_coursePasseFiltreByCourseKey(courseKey)` | `:2884` | périmètre favoris / suivies / toutes |
| `if (_conseilIANotifies.contains(key)) continue;` | `:2887` | **déduplication** (clé = `nom_lieu`) |
| `_conseilIASilencieux.remove(key)` | `:2907` | anti-rafale après reset |

**Déduplication persistée** (`:2789-2826`) :

```dart
static const String _conseilIANotifiesKey     = 'conseil_ia_notifies_v1';
static const String _conseilIAResumeDateKey   = 'conseil_ia_resume_date';
```

Ces deux clés vivent dans **SharedPreferences**. Toute modification de la
politique de purge SharedPreferences affecterait donc le Conseil IA — c'est
une raison supplémentaire, déjà respectée, de ne pas y toucher.

### 2.4 L'émission

`AlertService._addAlert(AppAlert)` — `:1579`

```dart
if (_resetEnCours) return false;          // :1584
if (_sentAlertIds.contains(alert.id)) return false;  // :1587  (déduplication durable)
```

Puis `_sendNativeNotification(...)`, dont le contrat est documenté `:166-197` :

> « émission native confirmée (`reponse == true`) OU entrée réellement persistée
> dans la file que le Worker lit »

`_addAlert` est aussi exposé aux tests via `emettreAlertePourTest(...)`
(`:2554-2567`), qui construit un `AppAlert(type: AlertType.conseilIA, …)`. C'est
la preuve que le chemin d'émission est **testable et testé**.

### 2.5 Le déclencheur périodique

`lib/services/data_refresh_service.dart:950-959`

> `verifierNouvellesCoursesConseilIA` est appelé à chaque rafraîchissement
> des données, **si les données ont changé**.

C'est ce qui explique les notifications reçues **sans action de l'utilisateur** :
le rafraîchissement est périodique (`DataRefreshService.init()` dans
`main.dart:183`, « immédiat + toutes les 15 min »).

---

## 3. Identification précise — interface utilisateur

| Fichier | Ligne | Rôle |
|---|---|---|
| `lib/screens/home_screen.dart` | `:109-115` | cache `_conseilIACached` |
| `lib/screens/home_screen.dart` | `:168-175` | `_conseilIA` — « **Conseil IA du Jour** ★ v9.6 : fixé pour TOUTE la journée » |
| `lib/screens/home_screen.dart` | `:298` | `recalculerCoursesConseilIA(reunions)` au retour d'onglet |
| `lib/screens/home_screen.dart` | `:533` | lecture pour le **bandeau** |
| `lib/screens/home_screen.dart` | `:688-689` | recalcul + vérification + message de bulle |
| `lib/screens/conseils_screen.dart` | `:413` | titre d'écran `'Conseils IA'` |
| `lib/screens/conseils_screen.dart` | `:817` | accès à `AlertService.instance` (réglage des critères) |
| `lib/screens/races_screen.dart` | `:750` | « Conseil IA — **type de pari recommandé** » |
| `lib/screens/widget_setup_screen.dart` | `:327` | `'Conseil IA'` dans la configuration du widget |
| `lib/screens/ia_performance_screen.dart` | `:3036` | « Conseils IA corrects / total par type de pari » |
| `lib/services/widget_service.dart` | `:220` | `AlertService.instance.coursesConseilIA` (widget d'écran d'accueil) |

Il existe donc :
- un **écran** dédié (`conseils_screen.dart`, onglet de navigation) ;
- un **bandeau** sur l'accueil, figé pour la journée ;
- une **recommandation de type de pari** dans l'écran des courses ;
- un **widget** d'écran d'accueil ;
- une **statistique de performance** (« Conseils IA corrects »).

---

## 4. Qualification : de quoi s'agit-il exactement ?

Votre §B6 demande de distinguer cinq catégories. Voici le classement, appuyé
sur ce qui précède.

| Catégorie | Verdict | Justification |
|---|---|---|
| **Véritable fonctionnalité interactive** | **OUI, mais avec une réserve** | Elle a un écran, des critères réglables par l'utilisateur, un état ON/OFF, des notifications, et une action (ouverture de l'application puis de l'écran). |
| Mécanisme intégré à la mémoire IA | **NON** | Le Conseil IA **lit** `scoreIA` ; il n'écrit rien dans la mémoire IA, ne participe pas à l'apprentissage, ne modifie aucun poids. `ia_memory_service.dart` ne le référence qu'à propos du **reset** (`:2281`) et d'un patron d'écriture (`:3068`). |
| Service de conseil | **OUI, c'est sa nature** | Il conseille (« quelles courses correspondent à tes critères »), il ne pronostique pas. |
| Système de notifications sans interface de dialogue | **NON** | Il y a une interface (`conseils_screen.dart`) et un réglage de critères. |
| Fonctionnalité ancienne ou renommée | **OUI, renommée** | Marqueurs `★ v10.23`, `v10.25`, `v10.63` : la fonctionnalité a été renommée et étendue au fil des versions. C'est pourquoi « IA interactive » ne la trouve pas. |

### La réserve, énoncée sans détour

Le mot « **interactive** » n'est **pas** exact au sens d'un dialogue. Il n'existe
aucun échange en langage naturel, aucune conversation, aucune réponse à une
question libre. L'interaction se limite à :

1. **régler** des critères (type de pari, hippodrome, discipline, confiance
   minimale) ;
2. **activer** ou désactiver l'alerte ;
3. **recevoir** des notifications et **ouvrir** l'écran correspondant.

C'est une **interactivité de configuration et de notification**, pas une
interactivité de dialogue.

> **Formulation exacte, à retenir** : il existe une fonctionnalité **« Conseil
> IA »**, active, notifiante, configurable, appuyée sur le score IA existant.
> Il n'existe **aucun agent conversationnel**. Appeler la première « IA
> interactive » est un abus de langage — mais nier son existence était une
> erreur, et c'est celle que je corrige ici.

---

## 5. Ce qui n'existe pas (recherche négative, avec méthode)

Pour que la recherche négative ait une valeur, elle doit dire **comment** elle
a été conduite.

| Recherche | Résultat | Interprétation |
|---|---|---|
| `AndroidNotificationChannel`, `NotificationChannel(` dans `lib/` | **0** | le canal est créé côté natif (Worker), pas en Dart |
| Service nommé `notif*` / `alert*` | `alert_service.dart`, `file_notifs_native.dart`, `gains_tardifs_notifies_store.dart`, `notif_file_v2.dart` | plusieurs chemins de notification coexistent |
| « dialogue », « chat », « conversation » dans `lib/services/` | aucun service correspondant | **pas d'agent conversationnel** |
| appel à une API externe de LLM dans `lib/services/alert_service.dart` | **aucun** | la fonctionnalité est **locale** |

**Conclusion négative étayée** : il n'existe pas d'agent conversationnel, pas
d'appel à un modèle de langage externe. La fonctionnalité est **déterministe et
locale**.

---

## 6. Conséquences pour le futur agent IA indépendant (§B7)

Ce que la recherche établit, et qui change la formulation du §B7 :

1. **Il n'y a rien à « migrer » au sens d'un composant d'IA.** Le Conseil IA
   n'est pas un moteur : c'est un **filtre + notificateur** au-dessus du score
   IA existant.
2. Ce qui est **réutilisable** pour le futur agent :
   - la **chaîne de notification** (`AlertService` + file persistée + Worker),
     qui a déjà résolu la déduplication, la reprise après échec et l'anti-rafale ;
   - les **clés de persistance** (`conseil_ia_notifies_v1`,
     `conseil_ia_resume_date`) comme modèle de déduplication quotidienne ;
   - les **critères utilisateur** (types, hippodromes, disciplines, confiance),
     qui expriment déjà une intention ;
   - l'**écran** `conseils_screen.dart` comme point d'ancrage d'une future
     interaction plus riche.
3. Ce qui ne doit **pas** être touché : `AlertService` porte des garanties
   mesurées (anti-doublon après restauration, comportement pendant le reset,
   `priseEnCharge`). Le futur agent doit **consommer** ces garanties, pas les
   réécrire.

**Interdiction maintenue** : aucune modification de notification dans le cadre
de ce chantier. Aucune correction n'est apportée ici, même si des maladresses
sont visibles (par exemple la clé de déduplication `'${nom}_${lieu}'`, moins
robuste qu'un `courseKey`) — ce n'est **pas** un défaut démontré produisant un
effet mesurable, donc ce n'est pas dans le périmètre.

---

## 7. Ce que ce document ne prétend pas

- Il ne prétend pas que le Conseil IA est une « IA interactive » au sens
  conversationnel : il démontre le contraire au §4.
- Il ne prétend pas avoir mesuré la fréquence réelle des notifications reçues
  par l'utilisateur : elle dépend de `DataRefreshService`, de l'état des
  données et des critères choisis. **Non mesurée.**
- Il ne prétend pas que tous les canaux de notification de l'application se
  réduisent au Conseil IA : `gains_tardifs_notifies_store.dart` et
  `file_notifs_native.dart` sont des chemins **distincts**, non analysés en
  détail ici car hors du périmètre de la question posée.
