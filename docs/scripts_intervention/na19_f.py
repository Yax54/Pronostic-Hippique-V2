# NA-19 : outsiders (cote absente, hors course, mention de rentabilité) et
# libellés du barème de mise. Aucun seuil, aucun point, aucune valeur de mise
# n'est modifié.
import sys
R = '/home/user/flutter_app/'
files = {}
ops = []
def load(rel):
    files[rel] = open(R + rel, encoding='utf-8').read()
def sub(rel, old, new, n=1):
    c = files[rel].count(old)
    ops.append((rel.split('/')[-1], old[:56].replace('\n', ' '), c, n))
    if c != n: return False
    files[rel] = files[rel].replace(old, new); return True
ok = True

# ── outsider_service.dart ────────────────────────────────────────────────
f = 'lib/services/outsider_service.dart'; load(f)
ok &= sub(f, """//  Détecte les "outsiders systématiques" : chevaux que le marché PMU
//  sous-estime régulièrement malgré un bon palmarès objectif.
//
//  Critères de détection :
//    ELO > 1600 (bon niveau prouvé) +
//    Cote moyenne > 8 (systématiquement sous-estimé par le marché) +
//    Taux Top3 > 45% sur les dernières courses
//
//  Ces chevaux sont statistiquement les plus rentables à long terme
//  car leur cote élevée compense largement leur probabilité réelle.
""", """//  Sélectionne, par SEUILS, des chevaux à cote élevée dont le palmarès est
//  bon : ELO ≥ 1600, cote DU JOUR ≥ 8, taux de Top 3 ≥ 45 % sur la musique
//  (au moins 5 courses).
//
//  ★ É10 renforcée / NA-19 — CE QUE CE SERVICE NE DÉMONTRE PAS.
//    • Aucune mesure n'établit que ces chevaux sont rentables : l'ancienne
//      mention de rentabilité à long terme a été retirée, faute de preuve.
//    • La cote lue est celle du jour, pas une moyenne : rien ne mesure une
//      sous-estimation « régulière » par le marché. Le champ `coteMoyenne`
//      garde son nom historique mais porte la cote du jour.
//    • Les seuils et le barème de points sont des constantes choisies.
//
//  ★ É10 renforcée / NA-19 — DEUX DÉFAUTS MESURÉS ET CORRIGÉS
//    (test `e10_na19_outsiders_mise_test.dart`, OU-01 et OU-02) :
//    • un cheval SANS cote était proposé : `coteDecimale` rend la sentinelle
//      99, qui passait le seuil « cote ≥ 8 » et recevait le maximum de points
//      de cote. Une cote absente n'est pas une cote de 99 contre 1 ;
//    • un cheval hors course (non-partant…) était proposé.
""")
ok &= sub(f, "import 'elo_service.dart';\n",
          "import 'elo_service.dart';\nimport 'probabilite_pari_marche.dart' show coteExploitable;\n")
ok &= sub(f, """    for (final p in course.partants) {
      final elo  = p.eloRating > 0 ? p.eloRating
""", """    for (final p in course.partants) {
      // ★ NA-19 : un cheval qui ne court pas n'est pas une opportunité.
      if (p.estHorsCourse) continue;
      final elo  = p.eloRating > 0 ? p.eloRating
""")
ok &= sub(f, """      final cote = p.coteDecimale;
      if (cote <= 0 || cote < _seuilCote) continue;
""", """      // ★ NA-19 : cote lue sur le texte de la source ; absente ou illisible
      //   ⇒ pas de sélection (jamais la sentinelle 99 de `coteDecimale`).
      final cote = coteExploitable(p);
      if (cote == null || cote < _seuilCote) continue;
""")

# ── course_detail_screen.dart ────────────────────────────────────────────
f = 'lib/screens/course_detail_screen.dart'; load(f)
ok &= sub(f, """            'Ces chevaux ont un bon niveau ELO mais une cote élevée. '
            'Le marché les sous-estime systématiquement — ce sont '
            'les paris potentiellement les plus rentables.',
""", """            'Chevaux à cote élevée aujourd\\'hui, avec un bon niveau ELO et '
            'un taux de Top 3 élevé sur leur musique. Sélection par seuils : '
            'leur rentabilité n\\'a pas été mesurée.',
""")
ok &= sub(f, "      _buildSectionTitle('💎 Outsiders systématiques'),\n",
             "      _buildSectionTitle('💎 Outsiders (sélection par seuils)'),\n")

# ── profile_progression_tab.dart ─────────────────────────────────────────
f = 'lib/widgets/profile/profile_progression_tab.dart'; load(f)
ok &= sub(f, """    final suggestions = [
      (label: 'Confiance < 60%', score: 50.0),
      (label: 'Confiance 60–75%', score: 68.0),
      (label: 'Confiance 75–88%', score: 80.0),
      (label: 'Confiance ≥ 88%', score: 92.0),
    ];
""", """    // ★ É10 renforcée / NA-19 — le score IA est une NOTE sur 100, pas un
    //   pourcentage de confiance ni une probabilité de gain. Les anciens
    //   libellés (« Confiance ≥ 88% »…) le présentaient comme tel. Les
    //   paliers et les montants sont inchangés ; seule leur présentation dit
    //   maintenant ce qu'ils sont : un barème conventionnel.
    final suggestions = [
      (label: 'Score IA < 60', score: 50.0),
      (label: 'Score IA de 60 à moins de 75', score: 68.0),
      (label: 'Score IA de 75 à moins de 88', score: 80.0),
      (label: 'Score IA ≥ 88', score: 92.0),
    ];
""")
ok &= sub(f, """              Text('Mise adaptative IA',
""", """              Text('Barème de mise selon le score IA',
""")
ok &= sub(f, """              'Basée sur votre mise habituelle de ${userPrefs.miseHabituelle.toStringAsFixed(0)} €',
              style: const TextStyle(color: Colors.white38, fontSize: 12)),
""", """              'Basée sur votre mise habituelle de ${userPrefs.miseHabituelle.toStringAsFixed(0)} €',
              style: const TextStyle(color: Colors.white38, fontSize: 12)),
          const SizedBox(height: 4),
          const Text(
              'Barème conventionnel : le score IA n\\'est pas une probabilité de gain '
              'et ce barème n\\'a pas été validé par une mesure de rentabilité.',
              style: TextStyle(color: Colors.white38, fontSize: 11, height: 1.3)),
""")

# ── ia_user_prefs_service.dart (commentaire seulement) ───────────────────
f = 'lib/services/ia_user_prefs_service.dart'; load(f)
ok &= sub(f, """  /// Mise suggérée selon la confiance IA (stratégie adaptative)
  double miseSuggeree(double scoreIA) {
""", """  /// Barème de mise selon le SCORE IA (note sur 100).
  ///
  /// ★ É10 renforcée / NA-19 — ce barème est CONVENTIONNEL : paliers 60, 75,
  /// 88 et multiplicateurs ×0,5 / ×1 / ×1,5 / ×2 sont des constantes choisies.
  /// Le score n'est pas une probabilité de gain et aucun étalonnage ne relie
  /// ces paliers à une rentabilité mesurée. Les valeurs sont inchangées ;
  /// l'unique écran qui les affiche (`profile_progression_tab.dart`) le dit.
  /// Ce barème n'est lu par aucun calcul de gain ni par aucune mise réelle.
  double miseSuggeree(double scoreIA) {
""")

for o in ops:
    print(('OK ' if o[2] == o[3] else 'KO ') + f"{o[2]}/{o[3]}  {o[0]:34s} {o[1]}")
if not ok:
    print('AUCUNE ÉCRITURE'); sys.exit(1)
for rel, s in files.items():
    open(R + rel, 'w', encoding='utf-8').write(s)
print('ÉCRIT', len(files), 'fichiers')
