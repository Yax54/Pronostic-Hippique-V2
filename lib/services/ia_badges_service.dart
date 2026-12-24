// ═══════════════════════════════════════════════════════════════════════════
//  IA BADGES SERVICE — v9.85
//  Système de badges et récompenses partagés avec l'IA
// ═══════════════════════════════════════════════════════════════════════════
import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../services/prefs_coherence.dart';

import 'coordination_restauration.dart'; // ★ ARB-30

// ─── Définition d'un badge ───────────────────────────────────────────────────
class IaBadge {
  final String id;
  final String emoji;
  final String titre;
  final String description;
  final String categorie; // 'analyse' | 'paris' | 'ia' | 'serie'
  final DateTime? debloqueLe;

  const IaBadge({
    required this.id,
    required this.emoji,
    required this.titre,
    required this.description,
    required this.categorie,
    this.debloqueLe,
  });

  bool get estDebloque => debloqueLe != null;

  IaBadge avecDate(DateTime date) => IaBadge(
    id: id, emoji: emoji, titre: titre,
    description: description, categorie: categorie,
    debloqueLe: date,
  );

  Map<String, dynamic> toJson() => {
    'id': id,
    'debloqueLe': debloqueLe?.toIso8601String(),
  };
}

// ─── Catalogue complet des badges ────────────────────────────────────────────
class IaBadgesCatalogue {
  static const List<IaBadge> tous = [
    // ── Analyse IA ──────────────────────────────────────────────────────────
    IaBadge(id: 'premiere_analyse',   emoji: '🔬', titre: 'Premier regard',      description: 'Lancer la première analyse journée',            categorie: 'analyse'),
    IaBadge(id: 'analyse_10',         emoji: '📊', titre: 'Analyste',             description: '10 analyses journées effectuées',               categorie: 'analyse'),
    IaBadge(id: 'analyse_50',         emoji: '🧠', titre: 'Cerveau actif',        description: '50 analyses journées effectuées',               categorie: 'analyse'),
    IaBadge(id: 'analyse_100',        emoji: '🎓', titre: 'Expert en données',    description: '100 analyses journées effectuées',              categorie: 'analyse'),
    IaBadge(id: 'courses_100',        emoji: '🏇', titre: '100 courses',          description: '100 courses analysées avec résultat',           categorie: 'analyse'),
    IaBadge(id: 'courses_300',        emoji: '💎', titre: 'Maître des courses',   description: '300 courses analysées avec résultat',           categorie: 'analyse'),
    IaBadge(id: 'taux_60',           emoji: '🎯', titre: 'Précision confirmée',   description: 'Taux de réussite IA ≥ 60% sur 30 jours',       categorie: 'analyse'),
    IaBadge(id: 'taux_75',           emoji: '🔥', titre: 'Excellence',            description: 'Taux de réussite IA ≥ 75% sur 30 jours',       categorie: 'analyse'),

    // ── Paris ────────────────────────────────────────────────────────────────
    IaBadge(id: 'premier_pari',       emoji: '🎫', titre: 'Premier ticket',       description: 'Placer le premier pari suivi',                  categorie: 'paris'),
    IaBadge(id: 'premiere_victoire',  emoji: '🏆', titre: 'Première victoire',    description: 'Gagner le premier pari',                        categorie: 'paris'),
    IaBadge(id: 'premier_quinte',     emoji: '⭐', titre: 'Premier Quinté',       description: 'Réussir un Quinté+',                           categorie: 'paris'),
    IaBadge(id: 'paris_10',          emoji: '🎰', titre: 'Parieur confirmé',      description: '10 paris enregistrés',                         categorie: 'paris'),
    IaBadge(id: 'paris_50',          emoji: '🃏', titre: 'Parieur expérimenté',   description: '50 paris enregistrés',                         categorie: 'paris'),
    IaBadge(id: 'gain_100',          emoji: '💰', titre: 'Centenaire',            description: 'Cumuler 100 € de gains nets',                  categorie: 'paris'),
    IaBadge(id: 'gain_500',          emoji: '🤑', titre: 'Grand gagnant',         description: 'Cumuler 500 € de gains nets',                  categorie: 'paris'),
    IaBadge(id: 'outlier',           emoji: '🦄', titre: 'L\'outsider payant',    description: 'Gagner avec un cheval à cote > 10',            categorie: 'paris'),

    // ── Séries ───────────────────────────────────────────────────────────────
    IaBadge(id: 'serie_3',           emoji: '🔗', titre: 'En série !',            description: '3 paris gagnants consécutifs',                  categorie: 'serie'),
    IaBadge(id: 'serie_5',           emoji: '⚡', titre: 'Inarrêtable',           description: '5 paris gagnants consécutifs',                  categorie: 'serie'),
    IaBadge(id: 'serie_10',          emoji: '👑', titre: 'Légendaire',            description: '10 paris gagnants consécutifs',                 categorie: 'serie'),
    IaBadge(id: 'rebond',            emoji: '💪', titre: 'Le rebond',             description: 'Gagner après 3 défaites consécutives',          categorie: 'serie'),

    // ── IA ───────────────────────────────────────────────────────────────────
    IaBadge(id: 'ia_1mois',          emoji: '🎂', titre: '1 mois ensemble',       description: 'L\'IA a 1 mois d\'existence',                  categorie: 'ia'),
    IaBadge(id: 'ia_6mois',          emoji: '🌟', titre: '6 mois ensemble',       description: 'L\'IA a 6 mois d\'existence',                  categorie: 'ia'),
    IaBadge(id: 'ia_1an',            emoji: '🎊', titre: '1 an ensemble',         description: 'L\'IA a 1 an d\'existence',                    categorie: 'ia'),
    IaBadge(id: 'ia_prenom',         emoji: '✏️', titre: 'Personnalisée',         description: 'Donner un prénom à l\'IA',                     categorie: 'ia'),
    IaBadge(id: 'backtesting_1',     emoji: '🔭', titre: 'Explorateur',           description: 'Lancer le premier backtesting',                 categorie: 'ia'),
  ];

  static IaBadge? findById(String id) {
    try {
      return tous.firstWhere((b) => b.id == id);
    } catch (_) {
      return null;
    }
  }
}

// ─── Service principal ───────────────────────────────────────────────────────
class IaBadgesService extends ChangeNotifier {
  static IaBadgesService? _instance;
  static IaBadgesService get instance {
    _instance ??= IaBadgesService._();
    return _instance!;
  }
  IaBadgesService._();

  static const _key = 'ia_badges_v1';

  // Map id → date de déblocage
  final Map<String, DateTime> _debloques = {};

  // Callback pour afficher la bulle de félicitations
  Function(IaBadge)? onNouveauBadge;

  List<IaBadge> get tousLesBadges {
    return IaBadgesCatalogue.tous.map((b) {
      final date = _debloques[b.id];
      return date != null ? b.avecDate(date) : b;
    }).toList();
  }

  List<IaBadge> get badgesDebloques =>
      tousLesBadges.where((b) => b.estDebloque).toList()
        ..sort((a, b) => b.debloqueLe!.compareTo(a.debloqueLe!));

  List<IaBadge> get badgesVerrouilles =>
      tousLesBadges.where((b) => !b.estDebloque).toList();

  // ══════════════════════════════════════════════════════════════════════
  //  ★ ARB-42 §1 — ACCESSEUR EN LECTURE SEULE POUR LE CONTRÔLE DE COHÉRENCE
  //
  //  POURQUOI IL EXISTE : `tousLesBadges` rend des copies d'`IaBadge` qui
  //  portent bien `debloqueLe`, mais parcourir tout le CATALOGUE pour
  //  retrouver les dates oblige l'appelant à filtrer `estDebloque` — et
  //  surtout ne donne aucun accès aux entrées du disque qu'un `init()`
  //  aurait ignorées (date illisible, par exemple). Le vérificateur de
  //  cohérence doit confronter LA DATE, pas seulement l'IDENTITÉ : sans cet
  //  accès, une restauration qui aurait conservé les bons identifiants avec
  //  des dates fausses passerait inaperçue.
  //
  //  ⚠️ PROTECTIONS ARB-35 RESPECTÉES, ET COMMENT :
  //    · AUCUNE ÉCRITURE — la méthode ne fait que lire `_debloques`.
  //    · AUCUN RECALCUL, AUCUN APPRENTISSAGE — aucune règle de badge n'est
  //      consultée : on ne regarde ni les seuils, ni les conditions
  //      d'attribution. Seules les entrées déjà présentes sont rendues.
  //    · AUCUN CHARGEMENT IMPLIQUÉ — `init()` n'est PAS appelée.
  //    · AUCUN EFFET SECONDAIRE — pas de `notifyListeners`, pas de callback
  //      `onNouveauBadge`, pas de sérialisation.
  //    · AUCUNE RÉFÉRENCE INTERNE MUTABLE EXPOSÉE — `_debloques` est copiée
  //      dans une nouvelle map ; modifier le résultat ne touche pas le service.
  //    · COPIE INDÉPENDANTE ET NON MODIFIABLE — `Map.unmodifiable`.
  // ══════════════════════════════════════════════════════════════════════

  /// Copie NON MODIFIABLE de `id → date de déblocage` telle qu'en mémoire.
  ///
  /// Lecture seule stricte, à usage de contrôle de cohérence (ARB-42 §1).
  Map<String, DateTime> get instantaneDebloques =>
      Map<String, DateTime>.unmodifiable(Map<String, DateTime>.of(_debloques));

  int get nbDebloques => _debloques.length;

  // ── Init ──────────────────────────────────────────────────────────────────
  static Future<void> init() async {
    final svc = instance;
    final sp  = await SharedPreferences.getInstance();
    final raw = sp.getString(_key);
    if (raw != null) {
      try {
        final map = jsonDecode(raw) as Map<String, dynamic>;
        map.forEach((id, dateStr) {
          final date = DateTime.tryParse(dateStr as String? ?? '');
          if (date != null) svc._debloques[id] = date;
        });
      } catch (_) {}
    }
  }

  // ── Débloquer un badge ────────────────────────────────────────────────────
  Future<bool> debloquer(String id) async {
    if (_debloques.containsKey(id)) return false; // déjà débloqué
    final badge = IaBadgesCatalogue.findById(id);
    if (badge == null) return false;

    // ★ ARB-30 — LA RÉSERVATION EST PRISE AVANT TOUTE MUTATION RAM.
    //
    //   Si une restauration est en cours, on renonce AVANT d'écrire dans
    //   `_debloques` : la mémoire n'est alors pas modifiée du tout, et rien
    //   ne peut être perdu en silence plus tard.
    if (!CoordinationRestauration.instance.demanderAutorisationEcriture()) {
      if (kDebugMode) {
        debugPrint('[IaBadges] déblocage de « $id » REPORTÉ : restauration en '
            'cours — aucune mutation RAM, aucune écriture disque');
      }
      return false;
    }

    try {
      final DateTime? avant = _debloques[id];
      _debloques[id] = DateTime.now();
      // ★★ TG70 : si le magasin REFUSE, le badge n'est pas persisté.
      final bool ecrite = await _sauvegarder();
      if (!ecrite) {
        // Remise à l'état d'avant : celui que porte réellement le disque.
        if (avant == null) {
          _debloques.remove(id);
        } else {
          _debloques[id] = avant;
        }
        if (kDebugMode) {
          debugPrint('[IaBadges] ⛔ écriture REFUSÉE — badge « $id » NON '
              'débloqué (RAM remise à l\'état du disque)');
        }
        return false;
      }
    } finally {
      // Libérée APRÈS l'écriture : la période de vol couvre l'`await` réel.
      CoordinationRestauration.instance.terminerEcriture();
    }
    notifyListeners();

    // Déclencher le callback pour la bulle
    onNouveauBadge?.call(badge.avecDate(_debloques[id]!));
    return true;
  }

  // ── Vérifier les badges automatiquement ──────────────────────────────────
  Future<void> verifierTout({
    required int nbCoursesAnalysees,
    required int nbAnalysesJournees,
    required double tauxReussite,
    required int nbParisTotal,
    required int nbParisGagnes,
    required double gainsNets,
    required int serieGagnante,
    required int seriePerdante,
    required bool aGagneQuinte,
    required bool aGagneOutsider,
    /// ★ ARB-33 — `null` = ancienneté INDÉTERMINÉE.
    ///
    ///   Ce paramètre était `required int`. Il devient optionnel nullable pour
    ///   qu'un appelant qui ne connaît PAS l'âge de l'IA ne soit pas obligé
    ///   d'inventer un `0`, qui aurait la même valeur qu'une IA née le jour
    ///   même. Les seuils ci-dessous sont INCHANGÉS (30 / 180 / 365) : quand
    ///   l'âge est `null`, les badges d'ancienneté ne sont simplement pas
    ///   attribués, exactement comme si le seuil n'était pas atteint.
    int? ageIaEnJours,
    required bool prenomPersonnalise,
    required bool backtestingLance,
  }) async {
    // ── Analyse ──────────────────────────────────────────────────────────────
    if (nbAnalysesJournees >= 1)   await debloquer('premiere_analyse');
    if (nbAnalysesJournees >= 10)  await debloquer('analyse_10');
    if (nbAnalysesJournees >= 50)  await debloquer('analyse_50');
    if (nbAnalysesJournees >= 100) await debloquer('analyse_100');
    if (nbCoursesAnalysees >= 100) await debloquer('courses_100');
    if (nbCoursesAnalysees >= 300) await debloquer('courses_300');
    if (tauxReussite >= 60)        await debloquer('taux_60');
    if (tauxReussite >= 75)        await debloquer('taux_75');

    // ── Paris ─────────────────────────────────────────────────────────────────
    if (nbParisTotal >= 1)         await debloquer('premier_pari');
    if (nbParisGagnes >= 1)        await debloquer('premiere_victoire');
    if (aGagneQuinte)              await debloquer('premier_quinte');
    if (nbParisTotal >= 10)        await debloquer('paris_10');
    if (nbParisTotal >= 50)        await debloquer('paris_50');
    if (gainsNets >= 100)          await debloquer('gain_100');
    if (gainsNets >= 500)          await debloquer('gain_500');
    if (aGagneOutsider)            await debloquer('outlier');

    // ── Séries ────────────────────────────────────────────────────────────────
    if (serieGagnante >= 3)        await debloquer('serie_3');
    if (serieGagnante >= 5)        await debloquer('serie_5');
    if (serieGagnante >= 10)       await debloquer('serie_10');
    if (seriePerdante >= 3 && nbParisGagnes > 0) await debloquer('rebond');

    // ── IA ────────────────────────────────────────────────────────────────────
    // ★ ARB-33 — un âge indéterminé (`null`) n'atteint aucun seuil. Aucun
    //   seuil n'est modifié : 30 / 180 / 365 restent les valeurs du contrat.
    if (ageIaEnJours != null) {
      if (ageIaEnJours >= 30)      await debloquer('ia_1mois');
      if (ageIaEnJours >= 180)     await debloquer('ia_6mois');
      if (ageIaEnJours >= 365)     await debloquer('ia_1an');
    }
    if (prenomPersonnalise)        await debloquer('ia_prenom');
    if (backtestingLance)          await debloquer('backtesting_1');
  }

  // ══════════════════════════════════════════════════════════════════════
  //  ★ ARB-30 — RACCORDEMENT À LA COORDINATION DES ÉCRITURES
  //
  //  POURQUOI CETTE RÉSERVATION EST PRISE AVANT `getInstance()`, ET PAS
  //  SIMPLEMENT VÉRIFIÉE AU DÉBUT DE `_sauvegarder()` :
  //
  //    Une garde placée dans `_sauvegarder()` serait TROP TARDIVE.
  //    `debloquer()` (l.137) mute `_debloques` puis appelle `_sauvegarder()`
  //    SANS frontière asynchrone : la mutation RAM est déjà faite quand
  //    `_sauvegarder()` démarre. Si la période critique s'ouvrait à cet
  //    instant, le refus empêcherait bien l'écriture disque — mais
  //    `_debloques` porterait déjà le badge, et la resynchronisation suivante
  //    l'emporterait sans qu'aucun disque ne l'ait jamais enregistré.
  //
  //    C'est pourquoi le producteur RÉSERVE AVANT de muter. Si la réservation
  //    échoue, il renonce AVANT de toucher à la mémoire.
  //
  //  CE QUE CE RACCORDEMENT NE CHANGE PAS :
  //    · le contenu écrit (`jsonEncode(map)`) est identique ;
  //    · le format persistant (`ia_badges_v1`) est identique ;
  //    · les règles d'attribution des badges sont intactes ;
  //    · la signature publique de `debloquer()` est inchangée.
  //
  //  ⚠️ ÉCART RÉSIDUEL DÉCLARÉ : si la réservation échoue, le badge n'est
  //     PAS débloqué (le catalogue n'est pas touché), mais `debloquer()`
  //     rend `false` exactement comme pour un badge déjà débloqué. Aucun
  //     appelant ne distingue les deux cas aujourd'hui — les badges ne sont
  //     pas une donnée financière. Le comportement reste donc sans danger,
  //     mais l'ambiguïté est réelle et ici documentée.
  // ══════════════════════════════════════════════════════════════════════

  /// ★★ AUDIT EXHAUSTIF 23/12 — TG70 : LE BOOLÉEN EST CONSULTÉ ET RENDU.
  ///
  /// DÉFAUT MESURÉ : `await sp.setString(_key, ...);` jetait le booléen
  /// (`false` = refus du magasin, SANS exception) et `debloquer()` rendait
  /// `true` juste après. Mesure AVANT correction (témoin TG70) :
  ///     [TG70] rendu=true | enRam=true | surDisque=false
  /// Le badge était annoncé débloqué, absent du disque, perdu au redémarrage.
  ///
  /// MÊME FAMILLE que TG69 (`PronosticResultatsRepository._sauvegarder`) :
  /// le retour est désormais PROPAGÉ ; l'appelant remet la RAM à l'état du
  /// disque et n'annonce pas un succès non persisté.
  Future<bool> _sauvegarder() async {
    // L'autorisation a été PRISE par l'appelant (`debloquer`) sur le MÊME
    // objet `_debloques` lu ici, sans frontière asynchrone entre la mutation
    // et cet appel. L'écriture est donc cohérente avec la RAM.
    try {
      final sp = await SharedPreferences.getInstance();
      final map = _debloques.map((k, v) => MapEntry(k, v.toIso8601String()));
      final bool ok = await PrefsCoherence.instance.ecrire(() => sp.setString(_key, jsonEncode(map)));
      if (!ok) {
        _nbRefuseesStockage++;
        if (kDebugMode) {
          debugPrint('[IaBadges] ⚠️ Sauvegarde REFUSÉE par le stockage sur '
              '`$_key` — persistance NON CONFIRMÉE');
        }
      }
      return ok;
    } catch (e) {
      _derniereErreurEcriture = e;
      if (kDebugMode) {
        debugPrint('[IaBadges] ⚠️ Exception pendant la sauvegarde : $e');
      }
      return false;
    }
    // Libération dans le `debloquer()` appelant, APRÈS cet `await` : la
    // période de vol couvre réellement l'écriture.
  }

  /// Nombre de refus d'écriture du magasin constatés sur `_sauvegarder()`.
  int _nbRefuseesStockage = 0;
  int get nbRefuseesStockage => _nbRefuseesStockage;

  Object? _derniereErreurEcriture;
  Object? get derniereErreurEcriture => _derniereErreurEcriture;

  // ══════════════════════════════════════════════════════════════════════
  //  ★ B5c — Vidage RAM pour reset complet
  // ══════════════════════════════════════════════════════════════════════

  /// Vide la RAM des badges SANS écrire sur le disque.
  ///
  /// Appelé exclusivement par `BackupService.reinitialiserComplet()`, APRÈS
  /// que `ia_badges_v1` a été supprimée du stockage.
  ///
  /// Pourquoi `_debloques.clear()` SUFFIT ici, contrairement aux étapes 1
  /// et 2 : ce service ne possède AUCUN flag `_charge`. `init()` (l.121)
  /// n'est appelé qu'une fois, au démarrage (main.dart:73), et n'est jamais
  /// rejoué après un reset. Il n'y a donc aucun lecteur paresseux à réarmer.
  ///
  /// Ce que ce vidage empêche réellement : `_sauvegarder()` (l.201) écrit la
  /// map ENTIÈRE. Sans ce clear, le prochain `debloquer()` — déclenché par
  /// « Analyser la journée » (ia_performance_screen.dart:1686 → :779) —
  /// réécrivait TOUTES les anciennes entrées, dates d'origine comprises.
  ///
  /// Pourquoi ne pas réutiliser `init()` ? Parce qu'il ne fait qu'AJOUTER
  /// (l.128-131) et n'a aucune branche `else` : sur clé absente il ne purge
  /// rien. Il ne peut donc pas servir de méthode de vidage.
  ///
  /// `notifyListeners()` — vérifié sans effet secondaire : aucun
  /// `watch/read/Consumer/Provider.of<IaBadgesService>` n'existe dans lib/,
  /// et l'unique écouteur direct (profile_profil_tab.dart:45) ne fait qu'un
  /// `setState` gardé par `mounted`. Aucune écriture, aucun async, aucune
  /// réentrance possible (`notifyListeners` n'est appelé dans aucun getter).
  ///
  /// ⚠️ Risques documentés, NON corrigés à cette étape :
  ///   R-4 une écriture en vol dans `_sauvegarder()` (suspendue l.202)
  ///       résume `_debloques` APRÈS l'await (l.203) : elle recréerait la
  ///       clé avec l'état COURANT, donc VIDE. Jamais les anciennes dates.
  ///   R-6 `_sauvegarder()` (l.201-205) n'a aucun try/catch, contrairement
  ///       aux services des étapes 1 et 2.
  ///   R-7 `init()` (l.121-134) ne fait pas de `clear()` avant de charger.
  ///       Sans effet aujourd'hui (appel unique sur singleton neuf), mais
  ///       latent si `init()` était un jour rejoué.
  void viderMemoirePourResetComplet() {
    final nb = _debloques.length;
    _debloques.clear();
    if (kDebugMode) {
      debugPrint('[IaBadges] 🧹 $nb badges vidés '
          '(reset complet, disque non réécrit)');
    }
    notifyListeners();
  }

  static const List<String> keysBackup = [_key];
}
