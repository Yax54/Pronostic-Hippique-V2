// ═══════════════════════════════════════════════════════════════════════════
//  IA PERSONALITY SERVICE — v9.85
//  Gère l'identité, le niveau, la forme et les messages de l'IA
// ═══════════════════════════════════════════════════════════════════════════
import 'dart:math';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../services/prefs_coherence.dart';

// ─── Niveaux de l'IA ────────────────────────────────────────────────────────
enum IaNiveau {
  debutante,   // 0–9 courses analysées
  apprentie,   // 10–29
  confirmee,   // 30–74
  experte,     // 75–149
  maitre,      // 150–299
  legende,     // 300+
}

extension IaNiveauExt on IaNiveau {
  String get label {
    switch (this) {
      case IaNiveau.debutante:  return 'Débutante';
      case IaNiveau.apprentie:  return 'Apprentie';
      case IaNiveau.confirmee:  return 'Confirmée';
      case IaNiveau.experte:    return 'Experte';
      case IaNiveau.maitre:     return 'Maître';
      case IaNiveau.legende:    return 'Légende';
    }
  }
  String get emoji {
    switch (this) {
      case IaNiveau.debutante:  return '🌱';
      case IaNiveau.apprentie:  return '📚';
      case IaNiveau.confirmee:  return '⚡';
      case IaNiveau.experte:    return '🔥';
      case IaNiveau.maitre:     return '💎';
      case IaNiveau.legende:    return '👑';
    }
  }
  String get description {
    switch (this) {
      case IaNiveau.debutante:  return 'Je commence à apprendre les courses hippiques.';
      case IaNiveau.apprentie:  return 'Je commence à reconnaître les patterns gagnants.';
      case IaNiveau.confirmee:  return 'Mon analyse devient de plus en plus précise.';
      case IaNiveau.experte:    return 'J\'ai développé une vraie intuition des courses.';
      case IaNiveau.maitre:     return 'Mon taux de réussite parle pour moi.';
      case IaNiveau.legende:    return 'Des centaines de courses m\'ont forgée.';
    }
  }
  int get coursesRequises {
    switch (this) {
      case IaNiveau.debutante:  return 0;
      case IaNiveau.apprentie:  return 10;
      case IaNiveau.confirmee:  return 30;
      case IaNiveau.experte:    return 75;
      case IaNiveau.maitre:     return 150;
      case IaNiveau.legende:    return 300;
    }
  }
  int get coursesProchain {
    switch (this) {
      case IaNiveau.debutante:  return 10;
      case IaNiveau.apprentie:  return 30;
      case IaNiveau.confirmee:  return 75;
      case IaNiveau.experte:    return 150;
      case IaNiveau.maitre:     return 300;
      case IaNiveau.legende:    return 999;
    }
  }
}

// ─── Forme du jour de l'IA ───────────────────────────────────────────────────
enum IaForme {
  enthousiaste,  // série gagnante ≥ 3
  confiante,     // taux récent ≥ 60%
  neutre,        // taux récent 40–60%
  prudente,      // taux récent 25–40%
  reflexive,     // série perdante ≥ 3
}

extension IaFormeExt on IaForme {
  String get label {
    switch (this) {
      case IaForme.enthousiaste: return 'Enthousiaste 🔥';
      case IaForme.confiante:    return 'Confiante ✨';
      case IaForme.neutre:       return 'Sereine 🧘';
      case IaForme.prudente:     return 'Prudente 🤔';
      case IaForme.reflexive:    return 'Réflexive 📖';
    }
  }
  String get emoji {
    switch (this) {
      case IaForme.enthousiaste: return '🔥';
      case IaForme.confiante:    return '✨';
      case IaForme.neutre:       return '🧘';
      case IaForme.prudente:     return '🤔';
      case IaForme.reflexive:    return '📖';
    }
  }
}

// ─── Avatars disponibles ─────────────────────────────────────────────────────
class IaAvatar {
  final String id;
  final String emoji;
  final String nom;
  const IaAvatar({required this.id, required this.emoji, required this.nom});

  static const List<IaAvatar> disponibles = [
    IaAvatar(id: 'robot',    emoji: '🤖', nom: 'Robot'),
    IaAvatar(id: 'jockey',   emoji: '🏇', nom: 'Jockey'),
    IaAvatar(id: 'cerveau',  emoji: '🧠', nom: 'Cerveau'),
    IaAvatar(id: 'etoile',   emoji: '⭐', nom: 'Étoile'),
    IaAvatar(id: 'diamant',  emoji: '💎', nom: 'Diamant'),
    IaAvatar(id: 'cristal',  emoji: '🔮', nom: 'Cristal'),
    IaAvatar(id: 'feu',      emoji: '🔥', nom: 'Feu'),
    IaAvatar(id: 'licorne',  emoji: '🦄', nom: 'Licorne'),
  ];

  static IaAvatar fromId(String id) =>
      disponibles.firstWhere((a) => a.id == id,
          orElse: () => disponibles.first);
}

// ═══════════════════════════════════════════════════════════════════════════
//  ★ ARB-33 — MODE D'INITIALISATION : POURQUOI CETTE DISTINCTION EXISTE
//
//  DÉFAUT MESURÉ AVANT CORRECTION (ARB-32, H3) :
//    `init()` écrivait `ia_date_installation = DateTime.now()` dès que la clé
//    était absente. Or une clé absente a TROIS causes possibles, et le code
//    les traitait comme une seule :
//      1. l'application n'a jamais été installée  → écrire est CORRECT ;
//      2. une sauvegarde ANCIENNE (antérieure à l'introduction de la clé) est
//         en cours de restauration              → écrire est FAUX ;
//      3. un retour arrière technique a rétabli un état SANS cette clé
//                                                → écrire est FAUX.
//    Dans les cas 2 et 3, la date était donc INVENTÉE **et PERSISTÉE** dans le
//    stockage restauré : une restauration se trouvait assimilée à une première
//    installation, ce qu'ARB-32 §3 puis ARB-33 interdisent.
//
//  CE QUI A ÉTÉ AJOUTÉ, ET RIEN DE PLUS :
//    un paramètre nommé [ModeInitPersonnalite] qui dit POURQUOI `init()` est
//    appelé. Il ne crée AUCUNE clé persistante, ne modifie AUCUNE formule, ni
//    niveau, ni forme, ni progression, ni apprentissage. Il ne change que la
//    décision « écrire la date, ou pas ».
//
//  ⚠️ LE DÉFAUT RESTE `rechargement`, PAS `premiereInstallation`.
//     Un appelant qui n'a pas été mis à jour obtient donc le comportement
//     PRUDENT (ne rien inventer), jamais le comportement destructeur. C'est le
//     seul défaut acceptable : une erreur d'oubli ne doit pas inventer une
//     date.
// ═══════════════════════════════════════════════════════════════════════════

/// ★ ARB-33 — POURQUOI [IaPersonalityService.init] est appelé.
enum ModeInitPersonnalite {
  /// Première installation RÉELLE : le contrat historique veut que la date du
  /// jour soit enregistrée. C'est le SEUL mode qui écrit `ia_date_installation`.
  premiereInstallation,

  /// Rechargement ordinaire au démarrage : la mémoire relit le stockage et ne
  /// crée rien. Si la clé manque, elle reste absente.
  rechargement,

  /// Rechargement après une RESTAURATION de sauvegarde : la mémoire relit
  /// l'état restauré. Si la sauvegarde ne portait pas la date, aucune date
  /// n'est inventée — la provenance de la date doit rester celle de la
  /// sauvegarde (ARB-33 §1).
  apresRestauration,

  /// Rechargement après un ROLLBACK technique : même règle, avec une
  /// exigence supplémentaire — l'absence authentique de la clé doit être
  /// restituée TELLE QUELLE, donc rien n'est réécrit (ARB-33 §1).
  apresRollback,
}

// ─── Service principal ───────────────────────────────────────────────────────
class IaPersonalityService extends ChangeNotifier {
  static IaPersonalityService? _instance;
  static IaPersonalityService get instance {
    _instance ??= IaPersonalityService._();
    return _instance!;
  }
  IaPersonalityService._();

  // ── Clés SharedPreferences ──────────────────────────────────────────────
  static const _keyPrenom        = 'ia_prenom';
  static const _keyAvatarId      = 'ia_avatar_id';
  static const _keyDateInstall   = 'ia_date_installation';
  static const _keyDerniereBuille = 'ia_derniere_bulle';
  static const _keyBulleActive   = 'ia_bulle_active';
  // ignore: unused_field
  static const _keyDernierMsg    = 'ia_dernier_message_jour';

  // ── État ────────────────────────────────────────────────────────────────
  String    _prenom        = 'Aria';
  String    _avatarId      = 'robot';
  /// ★ ARB-33 — `null` = date INDÉTERMINÉE. Ce n'est plus `DateTime.now()`,
  /// qui faisait passer une absence pour une date connue.
  DateTime? _dateInstall;

  /// ★ n°30 — Dernier refus d'écriture de la date d'installation, ou `null`.
  String? _derniereErreurDateInstall;
  String? get derniereErreurDateInstall => _derniereErreurDateInstall;
  bool      _bulleActive   = true;
  DateTime? _derniereBulle;

  // ── Données IA injectées depuis l'extérieur ──────────────────────────────
  int    _coursesAvecResultat = 0;
  double _tauxReussite        = 0.0;
  int    _meilleureSerieGagnante = 0;
  int    _pireSeriesPerdantes    = 0;

  // ── Getters publics ──────────────────────────────────────────────────────
  String   get prenom     => _prenom;
  String   get avatarId   => _avatarId;
  String   get avatarEmoji => IaAvatar.fromId(_avatarId).emoji;
  bool     get bulleActive => _bulleActive;

  // ══════════════════════════════════════════════════════════════════════
  //  ★ ARB-42 §1 — ACCESSIBILITÉ DES AUTRES CLÉS PERSISTÉES
  //
  //  POURQUOI : sur les 6 clés privées de ce service, 4 sont réellement
  //  observables de l'extérieur (`ia_prenom` par `prenom`, `ia_avatar_id` par
  //  `avatarId`, `ia_bulle_active` par `bulleActive`, `ia_date_installation`
  //  par `dateInstall`/`dateInstallConnue`). Il en manquait UNE :
  //  `ia_derniere_bulle` était écrite sur disque (`_sauvegarder`-like,
  //  l.432) et lue au chargement (l.371-373) sans aucun moyen de la
  //  confronter. Un contrôle de cohérence ne pouvait donc pas la vérifier.
  //
  //  ⚠️ PROTECTIONS ARB-35 RESPECTÉES :
  //    · AUCUNE ÉCRITURE — lecture du seul champ `_derniereBulle`.
  //    · AUCUN RECALCUL NI APPRENTISSAGE — aucune règle de personnalité
  //      n'est consultée ; `peutAfficherBulle()` n'est PAS appelée.
  //    · AUCUN CHARGEMENT IMPLIQUÉ — `init()` n'est PAS appelée.
  //    · AUCUN EFFET SECONDAIRE — pas de `notifyListeners`, pas d'écriture
  //      de la date du jour (c'est `marquerBulleAffichee()` qui écrit, et
  //      elle n'est pas touchée).
  //    · AUCUNE RÉFÉRENCE INTERNE MUTABLE EXPOSÉE — `DateTime` est immuable ;
  //      un `null` est rendu tel quel, sans substitution (ARB-33 : on
  //      n'invente jamais une date).
  // ══════════════════════════════════════════════════════════════════════

  /// Date de dernière bulle affichée, telle qu'en mémoire.
  ///
  /// `null` = jamais affichée OU valeur illisible : les deux cas sont
  /// indistinguables ici et le restent volontairement — le contrôle de
  /// cohérence les traite comme « rien à comparer », jamais comme « OK ».
  DateTime? get derniereBulle => _derniereBulle;

  /// ★ ARB-33 — SANS DATE, ON NE PRÉTEND PAS CONNAÎTRE L'ÂGE.
  ///
  /// ⚠️ CE GETTER LÈVE VOLONTAIREMENT QUAND LA DATE EST INDÉTERMINÉE.
  ///
  ///   Il rendait `_dateInstall`, initialisé à `DateTime.now()` : quand la clé
  ///   était absente, il rendait donc la date du jour comme si elle était
  ///   connue. C'est exactement l'invention qu'ARB-33 interdit.
  ///
  ///   Un getter nullable aurait été le choix évident, mais il aurait rendu
  ///   TOUS les appelants non vérifiés, et un `?.` oublié aurait produit un
  ///   `null` silencieux là où un âge est attendu. Une exception nommée oblige
  ///   l'appelant à traiter le cas : c'est préférable pour une donnée dont
  ///   l'absence doit rester visible.
  ///
  ///   Les appelants connus sont couverts : `ageLabel` et `ia_badges_service`
  ///   consultent [dateInstallConnue] avant d'appeler.
  DateTime get dateInstall {
    final d = _dateInstall;
    if (d == null) {
      throw StateError(
        'IaPersonalityService.dateInstall : date d\'installation '
        'INDÉTERMINÉE — aucune date authentique n\'est connue (ARB-33). '
        'Consulter dateInstallConnue avant tout usage.',
      );
    }
    return d;
  }

  /// Vrai si une date d'installation AUTHENTIQUE est connue.
  ///
  /// `false` = ni le stockage ni la sauvegarde n'en portaient, et aucune date
  /// n'a été inventée. Ce n'est PAS une erreur : ce peut être la situation
  /// légitime d'une sauvegarde antérieure à l'introduction de la clé.
  bool get dateInstallConnue => _dateInstall != null;

  /// Âge en jours, ou `null` quand la date est indéterminée.
  ///
  /// ★ ARB-33 §1 — « Ne pas assimiler automatiquement une ancienneté inconnue
  /// à zéro jour. » C'est pourquoi `null` est rendu au lieu de 0, et pourquoi
  /// [ageEnJours] (qui ne peut pas rendre `null`) reste réservé aux appelants
  /// ayant vérifié [dateInstallConnue].
  int? get ageEnJoursOuNull {
    final d = _dateInstall;
    if (d == null) return null;
    return DateTime.now().difference(d).inDays;
  }

  int get ageEnJours {
    final age = ageEnJoursOuNull;
    if (age == null) {
      throw StateError(
        'IaPersonalityService.ageEnJours : âge INDÉTERMINÉ (ARB-33). '
        'Consulter dateInstallConnue / ageEnJoursOuNull.',
      );
    }
    return age;
  }

  String get ageLabel {
    final j = ageEnJoursOuNull;
    // ★ ARB-33 — ancienneté inconnue ≠ ancienneté nulle. On le DIT.
    if (j == null) return 'ancienneté inconnue';
    if (j == 0)  return 'Née aujourd\'hui';
    if (j == 1)  return '1 jour';
    if (j < 30)  return '$j jours';
    if (j < 60)  return '1 mois';
    if (j < 365) return '${(j / 30).floor()} mois';
    final ans = (j / 365).floor();
    return ans == 1 ? '1 an' : '$ans ans';
  }

  IaNiveau get niveau {
    final n = _coursesAvecResultat;
    if (n >= 300) return IaNiveau.legende;
    if (n >= 150) return IaNiveau.maitre;
    if (n >= 75)  return IaNiveau.experte;
    if (n >= 30)  return IaNiveau.confirmee;
    if (n >= 10)  return IaNiveau.apprentie;
    return IaNiveau.debutante;
  }

  double get progressionNiveau {
    final niv = niveau;
    if (niv == IaNiveau.legende) return 1.0;
    final debut = niv.coursesRequises;
    final fin   = niv.coursesProchain;
    if (fin == debut) return 1.0;
    return ((_coursesAvecResultat - debut) / (fin - debut)).clamp(0.0, 1.0);
  }

  int get coursesRestantesProchainNiveau {
    final niv = niveau;
    if (niv == IaNiveau.legende) return 0;
    return niv.coursesProchain - _coursesAvecResultat;
  }

  IaForme get forme {
    if (_meilleureSerieGagnante >= 3) return IaForme.enthousiaste;
    if (_pireSeriesPerdantes >= 3)    return IaForme.reflexive;
    if (_tauxReussite >= 60)          return IaForme.confiante;
    if (_tauxReussite >= 40)          return IaForme.neutre;
    return IaForme.prudente;
  }

  // ── Initialisation ───────────────────────────────────────────────────────
  /// Relit le stockage dans la mémoire.
  ///
  /// ★ ARB-33 — LE MODE DÉCIDE SI LA DATE PEUT ÊTRE ÉCRITE.
  ///
  ///   Seul [ModeInitPersonnalite.premiereInstallation] écrit
  ///   `ia_date_installation`. Les trois autres modes RELISENT sans jamais
  ///   créer la clé : une restauration ou un retour arrière ne doivent pas
  ///   être assimilés à une première installation.
  ///
  ///   ⚠️ AUCUN AUTRE CHAMP N'EST AFFECTÉ PAR CE PARAMÈTRE. `_prenom`,
  ///   `_avatarId`, `_bulleActive`, `_derniereBulle` gardent exactement leur
  ///   sémantique historique.
  ///
  ///   ⚠️ PROVENANCE DE LA DATE, EN TOUTE TRANSPARENCE :
  ///     · clé présente et lisible  → date de la SAUVEGARDE (ou du stockage) ;
  ///     · clé absente + mode `premiereInstallation` → date du jour, écrite ;
  ///     · clé absente + tout autre mode → AUCUNE date, RIEN n'est écrit.
  ///   Le troisième cas est celui qui était faux avant ARB-33 : il inventait
  ///   une date ET la persistait.
  static Future<void> init({
    ModeInitPersonnalite mode = ModeInitPersonnalite.rechargement,
  }) async {
    final svc = instance;
    final prefs = await SharedPreferences.getInstance();

    // ── Date d'installation ────────────────────────────────────────────────
    final installStr = prefs.getString(_keyDateInstall);
    if (installStr != null) {
      // Une date restauREE (ou locale) est CONSERVÉE TELLE QUELLE.
      // `DateTime.tryParse` peut échouer sur une valeur corrompue : dans ce
      // cas on ne substitue PAS la date du jour (ce serait inventer), la date
      // reste indéterminée et la valeur fautive reste sur le disque pour
      // examen. Le comportement d'avant ARB-33 rendait `DateTime.now()` ici.
      svc._dateInstall = DateTime.tryParse(installStr);
    } else if (mode == ModeInitPersonnalite.premiereInstallation) {
      // SEUL cas légitime d'écriture : installation réelle, comportement
      // historique préservé à l'identique.
      //
      // ★ AUDIT 24/12 — CORRECTION (risque n°30) : LE BOOLÉEN EST CONSULTÉ.
      //
      //   ── LA CONSÉQUENCE FONCTIONNELLE MESURÉE ──────────────────────────
      //   `setString(ia_date_installation, …)` jetait son booléen. Sur un
      //   refus du magasin (false, SANS exception), `_dateInstall` était posé
      //   en RAM alors que RIEN n'était écrit — et ce chemin ne se reproduit
      //   JAMAIS (premiereInstallation n'a lieu qu'une fois). Au démarrage
      //   suivant, la clé était toujours absente, donc `_dateInstall = null` :
      //   l'âge de l'IA devenait INDÉTERMINÉ POUR TOUJOURS et les badges
      //   `ia_1mois`, `ia_6mois`, `ia_1an` (ia_badges_service.dart:270-273,
      //   gardés par `if (ageIaEnJours != null)`) ne pouvaient plus jamais se
      //   débloquer.
      //
      //   ── LE CORRECTIF ───────────────────────────────────────────────────
      //   La date n'est retenue QUE si le magasin l'a confirmée. Sur refus :
      //   `_dateInstall` reste `null` (cohérence RAM/disque, aucun mensonge sur
      //   l'âge) et le refus est mémorisé (`derniereErreurDateInstall`).
      //   Aucune invention de date (ARB-33) : on n'écrit rien d'autre.
      final maintenant = DateTime.now();
      final bool ok =
          await PrefsCoherence.instance.ecrire(() => prefs.setString(_keyDateInstall, maintenant.toIso8601String()));
      if (ok) {
        svc._dateInstall = maintenant;
        svc._derniereErreurDateInstall = null;
      } else {
        svc._dateInstall = null;
        svc._derniereErreurDateInstall =
            'date d\'installation NON mémorisée ($_keyDateInstall) : l\'âge de '
            'l\'IA restera INDÉTERMINÉ et les badges d\'ancienneté ne pourront '
            'pas se débloquer';
        if (kDebugMode) {
          debugPrint('[IaPersonality] ⚠️ ${svc._derniereErreurDateInstall}');
        }
      }
    } else {
      // ★ ARB-33 — RESTAURATION / ROLLBACK / RECHARGEMENT : on n'invente RIEN
      // et on N'ÉCRIT RIEN. L'absence de clé est un état légitime ; elle est
      // conservée telle quelle pour que le rollback puisse la restituer.
      svc._dateInstall = null;
    }

    svc._prenom      = prefs.getString(_keyPrenom)   ?? 'Aria';
    svc._avatarId    = prefs.getString(_keyAvatarId) ?? 'robot';
    svc._bulleActive = prefs.getBool(_keyBulleActive) ?? true;

    final bulleStr = prefs.getString(_keyDerniereBuille);
    if (bulleStr != null) {
      svc._derniereBulle = DateTime.tryParse(bulleStr);
    } else {
      // ★ ARB-42 §2 — LA MÉMOIRE NE SURVIT PAS À L'ABSENCE DE LA CLÉ.
      //
      //   DÉFAUT MESURÉ : sans cette branche, `_derniereBulle` CONSERVAIT la
      //   valeur d'un chargement antérieur quand la clé avait disparu du
      //   stockage. Une restauration qui ne portait pas `ia_derniere_bulle`
      //   laissait donc en RAM une date que le disque ne contenait plus, et
      //   la cohérence RAM/disque devenait indémontrable — pire, `init()`
      //   n'étant pas rejoué pour cette clé, l'écart pouvait durer.
      //
      //   ⚠️ CE N'EST PAS UNE INVENTION DE DATE (interdit par ARB-33) :
      //      `null` signifie EXACTEMENT « aucune bulle affichée dont la date
      //      soit connue ». C'est la valeur d'initialisation du champ
      //      (l.203 : `DateTime? _derniereBulle;`). On RESTAURE l'état que le
      //      disque décrit, on n'en fabrique aucun.
      //
      //   ⚠️ AUCUNE ÉCRITURE SUR LE DISQUE : cette branche ne fait que
      //      remettre le champ RAM à son défaut, exactement comme
      //      `_dateInstall = null` le fait déjà l.370 pour
      //      `ia_date_installation` (même raisonnement, même correction).
      svc._derniereBulle = null;
    }

    if (kDebugMode) {
      debugPrint('[IaPersonality] init(mode=${mode.name}) → '
          'date=${svc._dateInstall?.toIso8601String() ?? "INDÉTERMINÉE"}');
    }
  }

  // ── Mise à jour depuis IaStats ────────────────────────────────────────────
  void mettreAJourStats({
    required int coursesAvecResultat,
    required double tauxReussite,
    int meilleureSerieGagnante = 0,
    int pireSeriesPerdantes    = 0,
  }) {
    final changed = _coursesAvecResultat != coursesAvecResultat
        || _tauxReussite != tauxReussite;
    _coursesAvecResultat       = coursesAvecResultat;
    _tauxReussite              = tauxReussite;
    _meilleureSerieGagnante    = meilleureSerieGagnante;
    _pireSeriesPerdantes       = pireSeriesPerdantes;
    if (changed) notifyListeners();
  }

  // ── Modifier prénom ──────────────────────────────────────────────────────
  Future<void> setPrenom(String prenom) async {
    _prenom = prenom.trim().isEmpty ? 'Aria' : prenom.trim();
    final prefs = await SharedPreferences.getInstance();
    await PrefsCoherence.instance.ecrire(() => prefs.setString(_keyPrenom, _prenom));
    notifyListeners();
  }

  // ── Modifier avatar ──────────────────────────────────────────────────────
  Future<void> setAvatar(String avatarId) async {
    _avatarId = avatarId;
    final prefs = await SharedPreferences.getInstance();
    await PrefsCoherence.instance.ecrire(() => prefs.setString(_keyAvatarId, _avatarId));
    notifyListeners();
  }

  // ── Activer/désactiver la bulle ──────────────────────────────────────────
  Future<void> setBulleActive(bool active) async {
    _bulleActive = active;
    final prefs = await SharedPreferences.getInstance();
    await PrefsCoherence.instance.ecrire(() => prefs.setBool(_keyBulleActive, active));
    notifyListeners();
  }

  // ── Vérifier si la bulle peut s'afficher ────────────────────────────────
  bool peutAfficherBulle() {
    if (!_bulleActive) return false;
    if (_derniereBulle == null) return true;
    return DateTime.now().difference(_derniereBulle!).inMinutes >= 30;
  }

  Future<void> marquerBulleAffichee() async {
    _derniereBulle = DateTime.now();
    final prefs = await SharedPreferences.getInstance();
    await PrefsCoherence.instance.ecrire(() => prefs.setString(_keyDerniereBuille, _derniereBulle!.toIso8601String()));
  }

  // ════════════════════════════════════════════════════════════════════════
  //  GÉNÉRATEUR DE PHRASES IA CONTEXTUELLES
  // ════════════════════════════════════════════════════════════════════════

  /// Phrase sous le score d'un cheval (ex: "92/100 → Je me sens très confiant...")
  String phraseConfiance(double score, String nomCheval) {
    final rng = Random();
    if (score >= 88) {
      final phrases = [
        '$nomCheval me semble imbattable aujourd\'hui. Rarement aussi confiant(e).',
        'Mon analyse converge sur un seul nom : $nomCheval. C\'est net.',
        '$nomCheval coche toutes les cases. Je mise tout sur lui.',
        'Signal maximal sur $nomCheval. Les données ne mentent pas.',
      ];
      return phrases[rng.nextInt(phrases.length)];
    } else if (score >= 75) {
      final phrases = [
        '$nomCheval a de sérieux arguments. Je le recommande avec conviction.',
        'Bonne feeling sur $nomCheval — forme, jockey, terrain, tout y est.',
        '$nomCheval ressort clairement de mon analyse. Bonne pioche.',
        'Je vois $nomCheval gagner cette course. Ma confiance est élevée.',
      ];
      return phrases[rng.nextInt(phrases.length)];
    } else if (score >= 60) {
      final phrases = [
        '$nomCheval est mon choix, mais restez vigilant — la course est ouverte.',
        'Je penche pour $nomCheval sans être certain(e). Course équilibrée.',
        '$nomCheval a l\'avantage selon mes critères, mais il y a de la concurrence.',
        'Léger avantage pour $nomCheval dans mon analyse. À surveiller.',
      ];
      return phrases[rng.nextInt(phrases.length)];
    } else {
      final phrases = [
        'Course difficile à lire. $nomCheval est mon pari, mais avec prudence.',
        'Je m\'avance sur $nomCheval, mais honnêtement cette course est complexe.',
        '$nomCheval ressort en tête, de justesse. Miser raisonnablement.',
        'Incertitude forte sur cette course. $nomCheval sans grande conviction.',
      ];
      return phrases[rng.nextInt(phrases.length)];
    }
  }

  /// ★ v9.85 : Phrase contextuelle avec calibration hippodrome
  /// [tauxHippodrome] : taux de réussite historique de l'IA sur ce circuit (0.0–1.0)
  ///                    null = pas assez de données (< 5 courses)
  String phraseConfianceHippodrome(double score, String nomCheval, String hippodrome, double? tauxHippodrome) {
    final rng = Random();

    // Partie score — identique à phraseConfiance
    final phraseScore = phraseConfiance(score, nomCheval);

    // Partie hippodrome — ajoutée seulement si données fiables
    if (tauxHippodrome == null || hippodrome.isEmpty) return phraseScore;

    final pct = (tauxHippodrome * 100).round();
    String suffixe;
    if (tauxHippodrome >= 0.65) {
      final options = [
        'Je suis dans mon élément à $hippodrome — $pct% de réussite historique.',
        '$hippodrome me réussit bien ($pct% de victoires). Signal renforcé.',
        'Bon bilan à $hippodrome : $pct% de réussite. Confiance accrue.',
      ];
      suffixe = options[rng.nextInt(options.length)];
    } else if (tauxHippodrome >= 0.40) {
      final options = [
        'Circuit correct pour moi à $hippodrome ($pct% historique).',
        '$hippodrome : taux moyen de $pct%. Résultats variables sur ce circuit.',
        'Données moyennes à $hippodrome ($pct%) — analyse à prendre au sérieux mais pas aveuglément.',
      ];
      suffixe = options[rng.nextInt(options.length)];
    } else {
      final options = [
        'Je suis moins à l\'aise à $hippodrome ($pct% seulement) — prenez ça avec prudence.',
        '$hippodrome n\'est pas mon meilleur circuit ($pct% historique). Méfiance conseillée.',
        'Bilan difficile à $hippodrome ($pct%). Ma confiance doit être nuancée ici.',
      ];
      suffixe = options[rng.nextInt(options.length)];
    }

    return '$phraseScore $suffixe';
  }

  /// Message de bonjour matinal
  String messageMatin(String nomUtilisateur, int nbCourses) {
    final rng = Random();
    final prenom = nomUtilisateur.isNotEmpty ? nomUtilisateur : 'toi';
    final f = forme;
    if (f == IaForme.enthousiaste) {
      return 'Bonjour $prenom ! 🔥 Je suis en feu ces derniers jours. '
          'J\'ai analysé $nbCourses courses pour aujourd\'hui — allons gagner !';
    } else if (f == IaForme.confiante) {
      return 'Bonjour $prenom ! ✨ Belle journée en perspective. '
          '$nbCourses courses m\'attendent et je me sens bien.';
    } else if (f == IaForme.reflexive) {
      final phrases = [
        'Bonjour $prenom. Ces derniers jours m\'ont appris beaucoup. '
            'J\'ai revu mes critères — je suis prêt(e) à faire mieux. $nbCourses courses aujourd\'hui.',
        'Bonjour $prenom. Je me suis remis(e) en question après mes récents résultats. '
            'Mes analyses devraient être plus précises désormais.',
      ];
      return phrases[rng.nextInt(phrases.length)];
    } else {
      return 'Bonjour $prenom ! J\'ai préparé mon analyse de $nbCourses courses. '
          'Voyons ce que la journée nous réserve.';
    }
  }

  /// Message après une victoire
  String messageVictoire(String nomCheval) {
    final rng = Random();
    final phrases = [
      '🎉 $nomCheval a gagné ! Je savais que c\'était le bon choix.',
      '🏆 On a vu juste sur $nomCheval ! C\'est ça l\'analyse de données.',
      '✅ $nomCheval — je l\'avais dit ! Ce genre de résultat me motive à continuer.',
      '🎊 Magnifique victoire de $nomCheval ! Ma confiance était méritée.',
      '🔥 $nomCheval a confirmé mon analyse. Excellent !',
    ];
    return phrases[rng.nextInt(phrases.length)];
  }

  /// Message après une défaite
  String messageDefaite(String nomCheval) {
    final rng = Random();
    final phrases = [
      '😔 $nomCheval n\'a pas confirmé. Je vais analyser pourquoi.',
      '🤔 Raté sur $nomCheval. Chaque erreur m\'aide à m\'améliorer.',
      '📖 $nomCheval m\'a surpris(e). J\'ajuste mes critères pour la prochaine fois.',
      '💪 Pas de chance sur $nomCheval. On rebondit — la prochaine sera bonne.',
    ];
    return phrases[rng.nextInt(phrases.length)];
  }

  /// Message après l'analyse journée
  String messageApresAnalyse(int nbCourses, double tauxJour) {
    if (tauxJour >= 70) {
      return '✅ Excellente analyse ! $nbCourses courses traitées avec un taux '
          'de réussite de ${tauxJour.toStringAsFixed(0)}% aujourd\'hui. Je progresse.';
    } else if (tauxJour >= 50) {
      return '📊 Analyse terminée — $nbCourses courses. '
          'Taux de ${tauxJour.toStringAsFixed(0)}% aujourd\'hui. On fait mieux demain.';
    } else {
      return '📖 $nbCourses courses analysées. Journée difficile avec '
          '${tauxJour.toStringAsFixed(0)}% de réussite. J\'en tire des leçons.';
    }
  }

  /// Message de montée de niveau
  String messageMonteeNiveau(IaNiveau nouveauNiveau) {
    return '🎉 Nouveau niveau atteint : ${nouveauNiveau.emoji} ${nouveauNiveau.label} ! '
        '${nouveauNiveau.description} Merci pour ta confiance.';
  }

  /// Message bulle contextuelle (affiché dans l'overlay)
  ///
  /// ★ PC-15 / BL2-A21 — CHAÎNE D'ATTEINTE RÉTABLIE POUR `messageMatin`.
  ///   Chemin complet, vérifié : `HomeScreen.initState` →
  ///   `_declencherBulleMatinale()` (minuteur 2 s) → `_afficherBulleMatinale()`
  ///   → `messageBulle(...)` → `IaBubbleOverlayState.afficher()`, dont
  ///   l'overlay est monté à la racine (`main.dart` : `home: IaBubbleOverlay(
  ///   child: const MainNavigation())`). Le chemin était donc EFFECTIF, mais
  ///   `messageMatin` n'y était atteint que pour `heure < 10` **strictement**.
  ///   Entre 10 h et 14 h, la branche intermédiaire exigeait en plus
  ///   `courseDuJour != null` : sans conseil du jour, l'appel tombait dans la
  ///   branche générique et AUCUN message du matin n'était produit (plage
  ///   muette de 4 h sur 24, ≈ 46 % de la plage 7 h→20 h où l'utilisateur
  ///   ouvre l'application). La fenêtre du matin s'arrête désormais à
  ///   `heure < 14` — borne déjà présente dans le code, aucune valeur
  ///   nouvelle n'est introduite ; la branche « course qui se profile » ne
  ///   s'applique plus qu'aux journées où un conseil existe.
  String messageBulle({
    String nomUtilisateur = '',
    int nbCourses = 0,
    String? courseDuJour,
  }) {
    final heure = DateTime.now().hour;
    if (heure < 14) {
      // Le matin et le début d'après-midi : bonjour personnalisé.
      return messageMatin(nomUtilisateur, nbCourses);
    } else if (heure >= 20) {
      return '📊 La journée touche à sa fin. Pense à lancer l\'analyse pour que j\'apprenne de ces courses.';
    } else if (courseDuJour != null) {
      return '🏇 $courseDuJour se profile — c\'est là que je sens quelque chose de bon.';
    } else {
      return '💡 Consultez mes pronostics avant de miser — quelques courses intéressantes aujourd\'hui.';
    }
  }

  // ── Clés pour le backup ──────────────────────────────────────────────────
  static const List<String> keysBackup = [
    _keyPrenom,
    _keyAvatarId,
    _keyDateInstall,
    _keyBulleActive,
  ];
}
