import sys
R='/home/user/flutter_app/'
out={}
def rd(p): return open(R+p,encoding='utf-8').read()
def sub(s,anc,new,nom,n=1):
    if s.count(anc)!=n:
        print('ANCRE KO',nom,s.count(anc)); sys.exit(1)
    return s.replace(anc,new)

# ═════════════ utilitaire Wilson
out['lib/utils/intervalle_wilson.dart']=r'''// ═══════════════════════════════════════════════════════════════════════════
//  PC-09 (12/12/2026) — INTERVALLE DE WILSON POUR UNE PROPORTION
// ═══════════════════════════════════════════════════════════════════════════
//
//  À QUOI IL S'APPLIQUE : à une PROPORTION, c'est-à-dire `succes` réussites
//  parmi `effectif` essais binaires (une course est « meilleure » ou ne l'est
//  pas). Il dit dans quelle plage se trouve vraisemblablement la proportion
//  réelle, compte tenu du nombre de courses observées.
//
//  À QUOI IL NE S'APPLIQUE PAS : à une moyenne de rangs, à un ROI, à une
//  somme de gains, à un score. Ce ne sont pas des proportions d'essais
//  binaires ; leur appliquer cette formule produirait un intervalle faux.
//
//  POURQUOI WILSON ET NON « p ± 1,96·√(p(1−p)/n) » : cette dernière rend un
//  intervalle de largeur NULLE quand p vaut 0 ou 1 (« 3 sur 3 : 100 % ± 0 »),
//  ce qui affiche une certitude sur trois courses. Wilson reste dans [0 ; 1]
//  et garde une largeur honnête aux petits effectifs.
//
//  ⚠️ HYPOTHÈSE : essais indépendants. Des courses d'une même réunion ne le
//     sont pas tout à fait ; l'intervalle est donc un ordre de grandeur de
//     l'incertitude d'échantillonnage, pas une garantie.

import 'dart:math' as math;

/// Quantile bilatéral à 95 % de la loi normale.
const double kZ95 = 1.959963984540054;

class IntervalleProportion {
  const IntervalleProportion({
    required this.succes,
    required this.effectif,
    required this.bas,
    required this.haut,
  });

  final int succes;
  final int effectif;

  /// Bornes, dans [0 ; 1].
  final double bas;
  final double haut;

  double get proportion => succes / effectif;
  double get largeur => haut - bas;
}

/// Intervalle de Wilson de `succes / effectif`. `null` si la proportion
/// n'existe pas (effectif nul ou négatif) ou si les comptes sont incohérents
/// (`succes` négatif ou supérieur à `effectif`) : aucun intervalle n'est
/// alors inventé.
IntervalleProportion? intervalleWilson(int succes, int effectif,
    {double z = kZ95}) {
  if (effectif <= 0 || succes < 0 || succes > effectif) return null;
  if (!(z > 0) || !z.isFinite) return null;
  final double n = effectif.toDouble();
  final double p = succes / n;
  final double z2 = z * z;
  final double denom = 1 + z2 / n;
  final double centre = (p + z2 / (2 * n)) / denom;
  final double demi =
      z * math.sqrt(p * (1 - p) / n + z2 / (4 * n * n)) / denom;
  return IntervalleProportion(
    succes: succes,
    effectif: effectif,
    bas: math.max(0.0, centre - demi),
    haut: math.min(1.0, centre + demi),
  );
}
'''

# ═════════════ service
p='lib/services/statistiques_comparatives.dart'; s=rd(p)
a="import '../models/zt_models.dart' show ZtPartant;\n"
s=sub(s,a,a+"import '../utils/intervalle_wilson.dart';\n",'import')

a='''/// Le résultat complet de la résolution d'identité'''
if s.count(a)!=1:
    a='class StatistiquesComparatives {\n'
s=sub(s,a,r'''/// ★ E10-06 — ce que disent ENSEMBLE les deux sources d'arrivée officielle.
enum ConcordanceL0L1 {
  /// Aucune des deux sources ne porte d'arrivée.
  aucune,

  /// Une seule source porte une arrivée : rien à comparer.
  uneSeuleSource,

  /// Les deux sources portent la même arrivée.
  identiques,

  /// Les deux sources portent des arrivées DIFFÉRENTES sur les places
  /// qu'elles ont en commun.
  contradictoires,

  /// Mêmes premières places, mais L1 en connaît davantage que L0.
  l1PlusComplete,

  /// Mêmes premières places, mais L0 en connaît davantage que L1.
  l0PlusComplete,
}

/// ★ E10-06 — lecture d'une arrivée officielle, avec sa provenance et la
/// concordance des deux sources.
class LectureArriveeOfficielle {
  const LectureArriveeOfficielle({
    required this.arrivee,
    required this.source,
    required this.concordance,
  });

  /// L'arrivée RETENUE (règle inchangée : L0 d'abord, L1 sinon), ou `null`.
  final List<List<int>>? arrivee;

  /// `'L0'`, `'L1'`, ou `null` si aucune arrivée n'est retenue.
  final String? source;

  final ConcordanceL0L1 concordance;
}

/// ★ E10-07 — ce qu'une profondeur (TOP k) permet de dire.
enum EtatMesureProfondeur {
  /// La cohorte ne contient aucune course : il n'y a rien à mesurer.
  cohorteVide,

  /// Des courses existent, mais aucune ne réunit les deux états et un
  /// résultat officiel : la mesure est INDISPONIBLE faute de données.
  indisponible,

  /// Des courses ont été interrogées à cette profondeur, mais aucune n'a
  /// permis de conclure (arrivée officielle trop courte) : NON ÉVALUABLE.
  nonEvaluable,

  /// Au moins une course a été mesurée. La valeur affichée — même zéro —
  /// est une MESURE.
  mesuree,
}

'''+a,'types')

a='''  List<List<int>>? arriveeOfficiellePourIdentite(IdentiteCoursePmu identite) {
    if (!identite.estValide) return null;

    final List<List<int>>? l0 =
        ArriveeOfficielleService.instance.arrivee(identite.courseKey);
    if (l0 != null && l0.isNotEmpty) return l0;

    final EntreeResultatOfficiel? entree =
        ResultatOfficielRepository.instance.entreePourIdentite(identite);
    final List<List<int>>? l1 = entree?.arriveeGroupes;
    if (l1 != null && l1.isNotEmpty) return l1;

    //   ★ AUCUNE arrivée ⇒ `null`, jamais une liste vide présentée comme un
    //     résultat. « on ne sait pas » et « aucun cheval n'est arrivé » sont
    //     deux faits distincts.
    return null;
  }
'''
s=sub(s,a,r'''  List<List<int>>? arriveeOfficiellePourIdentite(IdentiteCoursePmu identite) =>
      lireArriveeOfficielle(identite).arrivee;

  /// ★ E10-06 (12/12/2026) — LES DEUX SOURCES SONT LUES, ET COMPARÉES.
  ///
  /// Avant : dès que L0 répondait, L1 n'était pas consultée. Une divergence
  /// entre les deux sources n'était donc ni vue, ni comptée, ni affichée.
  ///
  /// ⚠️ LA RÈGLE DE PRIORITÉ N'EST PAS MODIFIÉE : L0 d'abord, L1 sinon.
  ///    L'arrivée rendue est exactement celle d'avant. Seule s'ajoute la
  ///    CONSTATATION de la concordance. Choisir autrement en cas de
  ///    contradiction serait une règle métier nouvelle.
  ///
  /// ⚠️ AUCUNE arrivée ⇒ `null`, jamais une liste vide présentée comme un
  ///    résultat : « on ne sait pas » et « aucun cheval n'est arrivé » sont
  ///    deux faits distincts.
  static LectureArriveeOfficielle lireArriveeOfficielle(
      IdentiteCoursePmu identite) {
    if (!identite.estValide) {
      return const LectureArriveeOfficielle(
          arrivee: null, source: null, concordance: ConcordanceL0L1.aucune);
    }
    final List<List<int>>? l0Brut =
        ArriveeOfficielleService.instance.arrivee(identite.courseKey);
    final List<List<int>>? l1Brut = ResultatOfficielRepository.instance
        .entreePourIdentite(identite)
        ?.arriveeGroupes;
    final List<List<int>>? l0 =
        (l0Brut != null && l0Brut.isNotEmpty) ? l0Brut : null;
    final List<List<int>>? l1 =
        (l1Brut != null && l1Brut.isNotEmpty) ? l1Brut : null;

    if (l0 == null && l1 == null) {
      return const LectureArriveeOfficielle(
          arrivee: null, source: null, concordance: ConcordanceL0L1.aucune);
    }
    if (l0 == null || l1 == null) {
      return LectureArriveeOfficielle(
        arrivee: l0 ?? l1,
        source: l0 != null ? 'L0' : 'L1',
        concordance: ConcordanceL0L1.uneSeuleSource,
      );
    }
    return LectureArriveeOfficielle(
      arrivee: l0,
      source: 'L0',
      concordance: comparerArrivees(l0, l1),
    );
  }

  /// Compare deux arrivées place par place. À l'intérieur d'une même place,
  /// l'ordre des ex æquo ne compte pas.
  static ConcordanceL0L1 comparerArrivees(
      List<List<int>> l0, List<List<int>> l1) {
    final int communs = l0.length < l1.length ? l0.length : l1.length;
    for (int i = 0; i < communs; i++) {
      final List<int> a = List<int>.from(l0[i])..sort();
      final List<int> b = List<int>.from(l1[i])..sort();
      if (a.length != b.length) return ConcordanceL0L1.contradictoires;
      for (int j = 0; j < a.length; j++) {
        if (a[j] != b[j]) return ConcordanceL0L1.contradictoires;
      }
    }
    if (l0.length == l1.length) return ConcordanceL0L1.identiques;
    return l1.length > l0.length
        ? ConcordanceL0L1.l1PlusComplete
        : ConcordanceL0L1.l0PlusComplete;
  }

  /// Libellé d'une concordance À SIGNALER, ou `null` s'il n'y a rien à
  /// signaler (aucune source, une seule, ou deux sources identiques).
  static String? libelleConcordance(ConcordanceL0L1 c) {
    switch (c) {
      case ConcordanceL0L1.contradictoires:
        return 'Résultat officiel : sources L0 et L1 contradictoires '
            '(L0 retenue, règle inchangée)';
      case ConcordanceL0L1.l1PlusComplete:
        return 'Résultat officiel : L1 plus complète que L0 '
            '(L0 retenue, règle inchangée)';
      case ConcordanceL0L1.l0PlusComplete:
        return 'Résultat officiel : L0 plus complète que L1';
      case ConcordanceL0L1.aucune:
      case ConcordanceL0L1.uneSeuleSource:
      case ConcordanceL0L1.identiques:
        return null;
    }
  }

  /// ★ E10-07 — état d'une profondeur, à partir de trois effectifs :
  /// courses de la cohorte, courses interrogées à cette profondeur, courses
  /// réellement mesurées.
  static EtatMesureProfondeur etatMesureProfondeur({
    required int nbCourses,
    required int examinables,
    required int mesurables,
  }) {
    if (mesurables > 0) return EtatMesureProfondeur.mesuree;
    if (examinables > 0) return EtatMesureProfondeur.nonEvaluable;
    if (nbCourses > 0) return EtatMesureProfondeur.indisponible;
    return EtatMesureProfondeur.cohorteVide;
  }

  static String libelleEtatProfondeur({
    required int nbCourses,
    required int examinables,
    required int mesurables,
  }) {
    switch (etatMesureProfondeur(
        nbCourses: nbCourses,
        examinables: examinables,
        mesurables: mesurables)) {
      case EtatMesureProfondeur.mesuree:
        return 'mesurée sur $mesurables course(s) — un zéro est une mesure';
      case EtatMesureProfondeur.nonEvaluable:
        return 'non évaluable : $examinables course(s) interrogée(s), '
            'arrivée trop courte pour cette profondeur';
      case EtatMesureProfondeur.indisponible:
        return 'indisponible : aucune course avec les deux états et un '
            'résultat officiel';
      case EtatMesureProfondeur.cohorteVide:
        return 'cohorte vide : aucune course';
    }
  }

  /// ★ PC-09 — bornes de l'intervalle de Wilson à 95 % de `succes/effectif`,
  /// en pourcentage. `—` si la proportion n'existe pas (effectif nul) : aucun
  /// intervalle n'est affiché pour une proportion qui n'a pas été mesurée.
  static String bornesWilson95(int succes, int effectif) {
    final IntervalleProportion? ic = intervalleWilson(succes, effectif);
    if (ic == null) return '—';
    return '[${(ic.bas * 100).toStringAsFixed(1)} ; '
        '${(ic.haut * 100).toStringAsFixed(1)}]';
  }
''','arrivee')
out[p]=s

# ═════════════ panneau
p='lib/widgets/ia/statistiques_comparatives_panel.dart'; s=rd(p)
s=sub(s,'''        final List<List<int>>? arrivee = identite == null
            ? null
            : st.arriveeOfficiellePourIdentite(identite);
''','''        // ★ E10-06 : les deux sources sont lues et comparées. L'arrivée
        //   retenue est celle d'avant (L0 d'abord) ; une contradiction ou une
        //   différence de profondeur est COMPTÉE et affichée.
        final LectureArriveeOfficielle? lectureArrivee = identite == null
            ? null
            : StatistiquesComparatives.lireArriveeOfficielle(identite);
        final List<List<int>>? arrivee = lectureArrivee?.arrivee;
        final String? cleConcordance = lectureArrivee == null
            ? null
            : StatistiquesComparatives.libelleConcordance(
                lectureArrivee.concordance);
        if (cleConcordance != null) {
          situations[cleConcordance] = (situations[cleConcordance] ?? 0) + 1;
        }
''','lecture')
a='''            '${e.value > 0 ? " (${((a.profondeursAmeliorees[e.key] ?? 0) / e.value * 100).toStringAsFixed(1)} %)" : ""}',
'''
s=sub(s,a,a+'''            ' · IC 95 % ${StatistiquesComparatives.bornesWilson95(a.profondeursAmeliorees[e.key] ?? 0, e.value)}',
''','ic1')
a='''            '${a.profondeursDefavorables[e.key] ?? 0} / ${e.value}',
'''
s=sub(s,a,a[:-2]+'''
            ' · IC 95 % ${StatistiquesComparatives.bornesWilson95(a.profondeursDefavorables[e.key] ?? 0, e.value)}',
''','ic2')
a='''            '${a.profondeursInchangees[e.key] ?? 0} / ${e.value}',
          ),
'''
s=sub(s,a,a+'''          // ★ E10-07 : zéro mesuré, non évaluable, indisponible et cohorte
          //   vide sont quatre états distincts, nommés.
          _ligne(
            '   · état de la mesure',
            StatistiquesComparatives.libelleEtatProfondeur(
              nbCourses: a.nbCoursesConservees,
              examinables: a.profondeursExaminables[e.key] ?? 0,
              mesurables: e.value,
            ),
            couleur: Colors.white54,
          ),
''','etat')
a='''            '${e.value.tauxBenefiques == null ? "" : " (${(e.value.tauxBenefiques! * 100).toStringAsFixed(1)} %)"}',
'''
s=sub(s,a,a+'''            ' · IC 95 % ${StatistiquesComparatives.bornesWilson95(e.value.nbBenefiques, e.value.nbEvalues)}',
''','ic3')
a='''            '${e.value.tauxDefavorables == null ? "" : " (${(e.value.tauxDefavorables! * 100).toStringAsFixed(1)} %)"}',
'''
s=sub(s,a,a+'''            ' · IC 95 % ${StatistiquesComparatives.bornesWilson95(e.value.nbDefavorables, e.value.nbEvalues)}',
''','ic4')
a='''              '(${e.value.nbT10MeilleureQueT0}/${e.value.nbAppariees})',
'''
s=sub(s,a,a+'''              ' · IC 95 % ${StatistiquesComparatives.bornesWilson95(e.value.nbT10MeilleureQueT0, e.value.nbAppariees)}',
''','ic5')
out[p]=s

for p,s in out.items(): open(R+p,'w',encoding='utf-8').write(s)
print('OK',len(out),'fichiers')
