// ══════════════════════════════════════════════════════════════════════════
// R21 §7 — File de notifications Dart → Kotlin : sérialisation SANS PERTE.
//
// DÉFAUT CORRIGÉ
//   L'ancien format `'$id|$titre|$message|$timestamp'` était découpé côté
//   Kotlin par `entry.split("|")`. Toute notification dont le titre ou le
//   message contenait un `|` (ou était multiligne) était corrompue ou
//   silencieusement perdue.
//
// SOLUTION : un objet JSON par entrée, dans un tableau JSON.
//   - le contenu est transporté tel quel, sans échappement manuel ;
//   - `|`, sauts de ligne, accents, emoji, JSON imbriqué passent intacts ;
//   - la sérialisation est réversible (décodage → ré-encodage identique) ;
//   - les ANCIENNES entrées `a|b|c|d` restent lisibles (compatibilité).
//
// COMPATIBILITÉ : la clé physique reste `flutter.hippique_pending_notifs`
// dans `FlutterSharedPreferences` (clé logique côté Dart à corriger au §6).
// ══════════════════════════════════════════════════════════════════════════

import 'dart:convert';

/// ★ R21 §6 — CLÉ LOGIQUE de la file de notifications.
///
/// `shared_preferences` (paquet legacy) ajoute AUTOMATIQUEMENT le préfixe
/// `flutter.` à toute clé écrite. L'ancien code passait la clé
/// `'flutter.hippique_pending_notifs'`, qui devenait donc physiquement
/// `'flutter.flutter.hippique_pending_notifs'` — alors que le lecteur Kotlin
/// lit `'flutter.hippique_pending_notifs'`. La file n'était jamais lue.
///
/// Avec cette clé LOGIQUE corrigée, la clé PHYSIQUE devient
/// `'flutter.hippique_pending_notifs'`, exactement ce que Kotlin attend.
/// Kotlin n'a donc AUCUNE modification à faire pour cette clé.
const String kCleLogiqueFileNotifs = 'hippique_pending_notifs';

/// Clé physique correspondante (celle que lit le code natif).
const String kClePhysiqueFileNotifs = 'flutter.hippique_pending_notifs';

/// Ancienne clé LOGIQUE défectueuse — conservée UNIQUEMENT pour migrer.
const String kCleLogiqueFautive = 'flutter.hippique_pending_notifs';

/// Clé PHYSIQUE produite par l'ancienne clé logique défectueuse.
const String kClePhysiqueFautive = 'flutter.flutter.hippique_pending_notifs';


/// Catégorie d'une notification, qui détermine le canal Android à utiliser.
///
/// ⚠️ Le nom persisté (`name`) est un CONTRAT avec le lecteur Kotlin :
///    ne jamais renommer une valeur existante, seulement en ajouter.
enum CatNotif {
  depart10,
  depart30,
  favori,
  resultats,
  hebdo,
  elo,
  rappelAnalyse,
  gainTardif,
  nonPartant,
  conseilIA,
  rappelMise,
  courseImminente,
  inconnue,
}

/// Convertit un `AlertType` (nom textuel) en catégorie de routage.
///
/// Décision TECHNIQUE (autorisée) : la catégorie découle du type d'alerte,
/// pas d'une devinette sur le titre. Aucune règle métier n'est modifiée.
CatNotif catDepuisTypeAlerte(String type) {
  switch (type) {
    case 'courseCommence':
    case 'rappelMise':
      return CatNotif.depart10;
    case 'derniereChance':
      return CatNotif.depart30;
    case 'courseImminente':
      return CatNotif.courseImminente;
    case 'courseEnCours':
      return CatNotif.courseImminente;
    case 'resultatsGagnant':
    case 'resultatsPerdant':
      return CatNotif.resultats;
    case 'gainTardif':
      return CatNotif.gainTardif;
    case 'conseilIA':
      return CatNotif.conseilIA;
    // ★ R21 §ELO — la notification de progression ELO est routée vers le canal
    //   ELO EXISTANT (`CatNotif.elo` → `canalPour("elo")` → `CHANNEL_ELO`).
    //   Aucun nouveau canal n'est créé : `CatNotif.elo` existait déjà, et
    //   `catDepuisTitre` routait déjà « elo » vers lui. Sans cette ligne, le
    //   type `progressionElo` tomberait sur `CatNotif.inconnue`.
    case 'progressionElo':
      return CatNotif.elo;
    // `coteBaisse` est supprimé (§3) : conservé ici uniquement pour lire
    // d'éventuelles entrées héritées sans les casser.
    case 'coteBaisse':
      return CatNotif.inconnue;
    default:
      return CatNotif.inconnue;
  }
}

/// Routage de repli pour une entrée héritée sans catégorie explicite.
///
/// ⚠️ Corrige `else -> CHANNEL_COTES` : plus AUCUN titre ne tombe sur le
///    canal supprimé. Un titre non reconnu devient [CatNotif.inconnue] et
///    est CONSERVÉ + TRACÉ, jamais détruit ni détourné.
CatNotif catDepuisTitre(String titre) {
  final t = titre.toLowerCase();
  if (t.contains('départ dans 30') || t.contains('depart dans 30')) {
    return CatNotif.depart30;
  }
  if (t.contains('départ') || t.contains('depart')) return CatNotif.depart10;
  if (t.contains('favori')) return CatNotif.favori;
  if (t.contains('bilan') || t.contains('hebdo')) return CatNotif.hebdo;
  if (t.contains('cheval en forme') || t.contains('elo') || t.contains('progression')) {
    return CatNotif.elo;
  }
  if (t.contains('résultat') || t.contains('resultat') || t.contains('arrivée')) {
    return CatNotif.resultats;
  }
  if (t.contains('gain')) return CatNotif.gainTardif;
  if (t.contains('non-partant') || t.contains('non partant')) {
    return CatNotif.nonPartant;
  }
  if (t.contains('conseil')) return CatNotif.conseilIA;
  if (t.contains('analyse')) return CatNotif.rappelAnalyse;
  return CatNotif.inconnue;
}

/// ★ BLOC 3 / LOT 4 — A31 : PROVENANCE D'UNE ENTRÉE (champ optionnel `src`).
///
/// POURQUOI CE CHAMP EXISTE (mesuré le 31/12/2026)
///
///   `CatNotif.depart10` est une CATÉGORIE DE CANAL, pas un ÉVÉNEMENT : elle
///   reçoit QUATRE producteurs distincts (`catDepuisTypeAlerte` repliait
///   `courseCommence` et `rappelMise` sur `depart10`), et deux producteurs
///   `rappelMise` de nature différente (confirmation de suivi, rappel
///   quotidien). La catégorie ne permet donc PAS de savoir quel réglage
///   l'utilisateur a coupé : sans provenance, « raccorder le contrôle
///   correspondant » serait une devinette.
///
///   `src` porte donc l'ÉVÉNEMENT D'ORIGINE, écrit par le producteur AVANT
///   la conversion en catégorie. Il est OPTIONNEL et RÉTROCOMPATIBLE :
///     • absent (anciennes entrées, entrées héritées `a|b|c|d`) → aucune
///       provenance connue → le lecteur applique le comportement HISTORIQUE
///       et NE DEVINE AUCUNE ORIGINE ;
///     • présent → le lecteur peut raccorder le réglage correspondant.
///
///   ⚠️ La valeur est un contrat avec le lecteur Kotlin (`NotifCodec` /
///      `HippiqueWorker`) : ne jamais renommer une valeur, seulement en
///      ajouter.
class ProvenanceNotif {
  ProvenanceNotif._();

  /// Départ effectif de la course (réglage `activerCourseCommence`).
  static const String courseCommence = 'courseCommence';

  /// Annonce « dans X minutes » (réglage `activerCourseImminente`).
  static const String courseImminente = 'courseImminente';

  /// Course en cours (réglage `activerCourseEnCours`).
  static const String courseEnCours = 'courseEnCours';

  /// 30 min avant départ, pas encore misé (`activerDerniereChance`).
  static const String derniereChance = 'derniereChance';

  /// Conseil IA (`activerConseilIA`).
  static const String conseilIA = 'conseilIA';

  /// Progression ELO (`activerProgressionElo`).
  static const String progressionElo = 'progressionElo';

  /// Résultat de pari / résultats du jour (`activerResultats`).
  static const String resultats = 'resultats';

  /// Gain officiel arrivé après coup (`activerResultats`).
  static const String gainTardif = 'gainTardif';

  /// Rappel quotidien à heure fixe (`activerRappelQuotidien` + heure/minute).
  static const String rappelQuotidien = 'rappelQuotidien';

  /// Confirmation « Course suivie » après ajout d'un suivi.
  ///
  /// Réglage applicable = `activerRappelMise` : l'écran de réglages
  /// (`alert_settings_widgets.dart:285-286`) porte sur cette commande le
  /// libellé « Rappel de mise » et le sous-titre « Confirmation quand vous
  /// ajoutez un suivi ». C'est donc la règle que l'utilisateur voit et
  /// actionne — pas une déduction.
  static const String confirmationSuivi = 'confirmationSuivi';

  /// Rappel de mise proprement dit — AUCUN PRODUCTEUR ne l'émet aujourd'hui.
  /// Constant conservé pour que la valeur soit réservée et distincte.
  static const String rappelMise = 'rappelMise';

  /// Événements de course SANS réglage dédié dans `AlertConfig`.
  static const String nonPartant = 'nonPartant';
  static const String disqualification = 'disqualification';
  static const String retrait = 'retrait';
  static const String reanalyse = 'reanalyse';
  static const String resultatOfficiel = 'resultatOfficiel';

  /// Toutes les valeurs connues (pour les tests de contrat).
  static const List<String> toutes = <String>[
    courseCommence,
    courseImminente,
    courseEnCours,
    derniereChance,
    conseilIA,
    progressionElo,
    resultats,
    gainTardif,
    rappelQuotidien,
    confirmationSuivi,
    rappelMise,
    nonPartant,
    disqualification,
    retrait,
    reanalyse,
    resultatOfficiel,
  ];
}

/// Une entrée de la file, en schéma V2.
class EntreeNotifV2 {
  final int id;
  final CatNotif cat;
  final String titre;
  final String message;
  final int timestampMs;

  /// ★ A31 — provenance (événement d'origine), ou `null` si inconnue
  /// (ancienne entrée, entrée héritée, ou producteur sans provenance).
  final String? src;

  /// Identité exacte du gain tardif pour le tap après reprise native.
  final String? cible;

  const EntreeNotifV2({
    required this.id,
    required this.cat,
    required this.titre,
    required this.message,
    required this.timestampMs,
    this.src,
    this.cible,
  });

  Map<String, dynamic> toMap() => {
        'v': 2,
        'id': id,
        'cat': cat.name,
        't': titre,
        'm': message,
        'ts': timestampMs,
        // ⚠️ ÉCRIT SEULEMENT QUAND IL PORTE UNE INFORMATION : une entrée sans
        //    provenance reste, au caractère près, l'ancien format — donc
        //    lisible par un ancien décodeur sans rien ignorer.
        if (src != null) 'src': src,
        if (cible != null) 'cible': cible,
      };

  String encoder() => jsonEncode(toMap());

  /// Décode une entrée. Rend `null` si elle est ILLISIBLE — auquel cas
  /// l'appelant doit la CONSERVER telle quelle (jamais la détruire).
  static EntreeNotifV2? decoder(String brut) {
    if (brut.startsWith('{')) {
      try {
        final m = jsonDecode(brut) as Map<String, dynamic>;
        final catNom = m['cat'] as String? ?? '';
        return EntreeNotifV2(
          id: (m['id'] as num?)?.toInt() ?? 0,
          cat: CatNotif.values.firstWhere(
            (c) => c.name == catNom,
            orElse: () => CatNotif.inconnue,
          ),
          titre: m['t'] as String? ?? '',
          message: m['m'] as String? ?? '',
          timestampMs: (m['ts'] as num?)?.toInt() ?? 0,
          // ★ A31 — provenance tolérante : un type inattendu ou absent rend
          //   `null` (= provenance INCONNUE). On ne devine jamais une origine.
          src: (m['src'] is String && (m['src'] as String).isNotEmpty)
              ? m['src'] as String
              : null,
          cible: (catNom == 'gainTardif' &&
                  m['cible'] is String &&
                  (m['cible'] as String).startsWith('gainTardif_') &&
                  (m['cible'] as String).length > 'gainTardif_'.length)
              ? m['cible'] as String
              : null,
        );
      } catch (_) {
        return null;
      }
    }
    // Ancien format à 4 champs — lecture seule, conservé pour ne rien perdre.
    // ⚠️ L'ancienne écriture ne protégeait PAS le contenu : un message
    //    contenant `|` y a produit plus de 4 segments. Le timestamp est donc
    //    lu sur le DERNIER segment (et non en position 3), sinon ces entrées
    //    héritées deviendraient illisibles et seraient perdues.
    final parts = brut.split('|');
    if (parts.length < 4) return null;
    final id = int.tryParse(parts[0]);
    final ts = int.tryParse(parts[parts.length - 1]);
    if (id == null || ts == null) return null;
    final titre = parts[1];
    return EntreeNotifV2(
      id: id,
      cat: catDepuisTitre(titre),
      titre: titre,
      message: parts.sublist(2, parts.length - 1).join('|'),
      timestampMs: ts,
    );
  }
}
