/// ★ v10.53 — Normalisation discipline pour affichage UI uniquement.
///
/// RÈGLE D'OR :
///   • Couche LECTURE uniquement — ne modifie jamais les données brutes PMU.
///   • [disciplineBrute] (ZtReunion.discipline) reste inchangé partout.
///   • NE PAS utiliser pour l'apprentissage IA :
///       → IaPoidsAdaptatifs.normaliseDiscipline() → keys 'trot_attele' / 'plat' / etc.
///       → EloService.normaliserDiscipline()        → normaliseur interne ELO
///   • Utiliser UNIQUEMENT pour : filtres UI, chips, labels affichés à l'utilisateur.
///
/// Catégories canoniques retournées :
///   'Trot'     — Trot Attelé, Trot Monté, Course Attelée, Attelé, Trot …
///   'Monté'    — Trot Monté, Monté
///   'Plat'     — Plat, Course Plate
///   'Obstacle' — Haies, Steeple-Chase, Steeple Chase, Steeple, Cross, Obstacle
///   'Autre'    — string vide ou non reconnue
///
/// Fallback : si non reconnu et non vide → retourne la valeur brute trimée
///            (évite de masquer une discipline inconnue).
library;

/// Liste canonique des disciplines UI — ordre d'affichage stable.
const List<String> disciplinesUICanoniques = ['Trot', 'Monté', 'Plat', 'Obstacle'];

/// Normalise une string discipline brute PMU vers un label UI canonique.
///
/// Exemples :
///   'TROT ATTELE'       → 'Trot'
///   'trot attelé'       → 'Trot'
///   'Course attelée'    → 'Trot'
///   'TROT MONTE'        → 'Monté'
///   'trot monté'        → 'Monté'
///   'PLAT'              → 'Plat'
///   'Steeple-Chase'     → 'Obstacle'
///   'Steeple Chase'     → 'Obstacle'
///   'STEEPLE'           → 'Obstacle'
///   'HAIES'             → 'Obstacle'
///   'CROSS'             → 'Obstacle'
///   'OBSTACLE'          → 'Obstacle'
///   ''                  → 'Autre'
///   'Inconnue'          → 'Inconnue'  (fallback brute)
String normaliserDisciplineUI(String raw) {
  final d = raw.toLowerCase().trim();

  if (d.isEmpty) return 'Autre';

  // ── Obstacle (haies, steeple, cross, obstacle) ─────────────────────────
  if (d.contains('haie') ||
      d.contains('obstacle') ||
      d.contains('steeple') ||
      d.contains('cross')) {
    return 'Obstacle';
  }

  // ── Monté — AVANT Trot : "trot monté" contient "mont" et "trot" ────────
  // ⚠️ Même piège que "Désordre/Ordre" : tester Monté avant Trot générique.
  if (d.contains('mont')) return 'Monté';

  // ── Trot (attelé, course attelée, trot générique) ─────────────────────
  if (d.contains('attel') || d.contains('trot')) return 'Trot';

  // ── Plat ───────────────────────────────────────────────────────────────
  if (d.contains('plat')) return 'Plat';

  // ── Fallback : valeur brute trimée (non vide, non reconnue) ────────────
  // Permet de détecter de nouvelles disciplines sans masquer des données.
  return raw.trim();
}

// ═══════════════════════════════════════════════════════════════════════════
//  ★ AUDIT 24/12 — CLASSIFICATION MÉTIER GALOP (une seule règle)
//
//  Classification métier (consigne du 24/12) :
//    · Galop      = Plat ∪ Obstacle
//    · Obstacle   = Haies ∪ Steeple-chase ∪ Cross
//    · Trot       = Attelé ∪ Monté
//
//  ── POURQUOI CE PRÉDICAT EXISTE ─────────────────────────────────────────
//  `lib/services/ia_pronostic_engine.dart` portait DEUX copies divergentes
//  de la même liste, toutes deux écrites :
//      contains('plat') || contains('haie') || contains('steeple')
//  `ZoneTurfService._pmuDisciplineToZt` (l.3227) produit SIX libellés :
//  « Plat », « Haies », « Steeple Chase », « Attelé », « Monté », « Cross ».
//  « Steeple Chase » était donc reconnu (il contient « steeple »), mais
//  « Cross » ne l'était par AUCUNE branche : une course de cross-country
//  recevait la neutralité (50,0) du critère `poidsRel` et le seuil de vitesse
//  du trot — alors qu'elle appartient au galop.
//
//  C'est une erreur de RECONNAISSANCE DE DISCIPLINE, non une question de
//  pertinence mathématique : ni le barème de `scorePoids`, ni le poids
//  `poidsRel` (0,03), ni le seuil de vitesse (13,0 / 8,5) ne sont changés.
//
//  ⚠️ FONCTION PURE ET TOTALE : aucune lecture, aucune écriture, aucune
//     horloge. Un libellé non reconnu rend `false` (comportement inchangé :
//     neutralité), jamais une devinette.
// ═══════════════════════════════════════════════════════════════════════════
bool estDisciplineGalop(String? discipline) {
  if (discipline == null) return false;
  final String d = discipline.toLowerCase();
  if (d.trim().isEmpty) return false;
  // Obstacle (haies, steeple-chase, cross, obstacle générique)
  if (d.contains('haie') ||
      d.contains('steeple') ||
      d.contains('cross') ||
      d.contains('obstacle')) {
    return true;
  }
  // Plat
  if (d.contains('plat')) return true;
  return false;
}
