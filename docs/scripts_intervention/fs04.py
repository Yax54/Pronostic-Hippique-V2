import sys
R='/home/user/flutter_app/'
out={}
def rd(p): return open(R+p,encoding='utf-8').read()
def sub(s,anc,new,nom):
    if s.count(anc)!=1:
        print('ANCRE KO',nom,s.count(anc)); sys.exit(1)
    return s.replace(anc,new)

# ───────────── instantane_t0.dart
p='lib/services/instantane_t0.dart'; s=rd(p)
cls='''/// ★ FS-04 (12/12/2026) — L'ELO AUTHENTIQUEMENT UTILISÉ À T₀, PAR PARTANT.
///
/// CONSTAT MESURÉ (`e10_formule_s_equivalence_test.dart`, FS-04) : le calcul de
/// contrôle relisait l'ELO COURANT (`EloService.enrichirAvecElo`). Une arrivée
/// enregistrée entre T₀ et t modifiait donc `C(t)` sans qu'aucune donnée PMU
/// n'ait changé (écart mesuré : 0,7134) : le différentiel `C(t) − B`
/// attribuait à l'actualisation un effet de l'apprentissage ELO.
///
/// CE QUI EST CONSERVÉ : les trois valeurs portées par le partant AU MOMENT où
/// `B` a été calculé — celles que `_calculerScoreBrutEtCriteres` a lues. Rien
/// n'est recalculé, rien n'est déduit d'un score.
///
/// ⚠️ HORS EMPREINTE, VOLONTAIREMENT : `calculerEmpreinte` n'est pas modifiée,
///    les empreintes historiques restent valides. L'intégrité est néanmoins
///    vérifiable : le critère ELO que ces valeurs produisent doit être celui
///    figé dans `bruts[].criteres.elo`, qui est dans l'empreinte (voir
///    `controlerCourseT0`).
/// ⚠️ L'ELO GÉNÉRAL N'EST PAS GELÉ : `EloService` continue d'apprendre. Seul
///    le calcul de contrôle d'UNE course relit la valeur qu'il avait à T₀.
class EloFigeT0 {
  final String numero;
  final double rating;
  final int nbCourses;
  final double variationMois;

  const EloFigeT0({
    required this.numero,
    required this.rating,
    required this.nbCourses,
    required this.variationMois,
  });

  Map<String, dynamic> toJson() => <String, dynamic>{
        'numero': numero,
        'rating': rating,
        'nb_courses': nbCourses,
        'variation_mois': variationMois,
      };

  /// Rend `null` si l'entrée n'est pas lisible : une valeur ELO illisible
  /// n'est jamais remplacée par un nombre par défaut.
  static EloFigeT0? lire(Object? brut) {
    if (brut is! Map) return null;
    final Object? n = brut['numero'];
    final Object? r = brut['rating'];
    final Object? c = brut['nb_courses'];
    final Object? v = brut['variation_mois'];
    if (n is! String || n.isEmpty) return null;
    if (r is! num || c is! int || v is! num) return null;
    final double rating = r.toDouble();
    final double variation = v.toDouble();
    if (!rating.isFinite || !variation.isFinite) return null;
    return EloFigeT0(
        numero: n, rating: rating, nbCourses: c, variationMois: variation);
  }
}

'''
s=sub(s,'class ScoreNormaliseT0 {',cls+'class ScoreNormaliseT0 {','classe')
a='''  final List<ScoreBrutT0> bruts;
  final List<ScoreNormaliseT0> normalises;
'''
s=sub(s,a,a+'''
  /// ★ FS-04 — ELO utilisé à T₀, par partant. `null` pour un instantané
  /// antérieur à cette conservation : la valeur n'est alors PAS reconstituée,
  /// et le calcul de contrôle le déclare (`ResultatControleT0.eloFige`).
  final List<EloFigeT0>? eloT0;
''','champ')
s=sub(s,'''    required this.bruts,
    required this.normalises,
  });
''','''    required this.bruts,
    required this.normalises,
    this.eloT0,
  });
''','ctor')
s=sub(s,'''        'normalises': normalises.map((e) => e.toJson()).toList(growable: false),
      };
''','''        'normalises': normalises.map((e) => e.toJson()).toList(growable: false),
        // ★ FS-04 : clé ABSENTE (et non `null`) quand rien n'a été conservé,
        //   pour qu'un instantané historique se resérialise à l'identique.
        if (eloT0 != null)
          'elo_t0': eloT0!.map((e) => e.toJson()).toList(growable: false),
      };
''','toJson')
s=sub(s,'''              ScoreNormaliseT0.fromJson(Map<String, dynamic>.from(e as Map)))
          .toList(growable: false),
    );
  }
''','''              ScoreNormaliseT0.fromJson(Map<String, dynamic>.from(e as Map)))
          .toList(growable: false),
      eloT0: _lireEloT0(j['elo_t0']),
    );
  }

  /// ★ FS-04 — lecture TOUT OU RIEN : une seule entrée illisible ou un numéro
  /// répété rend l'ensemble indisponible (`null`). Un ELO figé partiel ferait
  /// calculer une partie du champ avec l'ELO de T₀ et l'autre avec le courant.
  static List<EloFigeT0>? _lireEloT0(Object? brut) {
    if (brut is! List) return null;
    final List<EloFigeT0> lus = <EloFigeT0>[];
    final Set<String> vus = <String>{};
    for (final Object? e in brut) {
      final EloFigeT0? v = EloFigeT0.lire(e);
      if (v == null || !vus.add(v.numero)) return null;
      lus.add(v);
    }
    return List<EloFigeT0>.unmodifiable(lus);
  }
''','fromJson')
out[p]=s

# ───────────── ia_pronostic_engine.dart
p='lib/services/ia_pronostic_engine.dart'; s=rd(p)
a='''/// Motif : normalisation impossible, la raison vient de l'instantané.
const String kMotifControleNormalisationNonEffectuee =
    'normalisation_non_effectuee';
'''
s=sub(s,a,a+'''
/// ★ FS-04 — motifs pour lesquels le calcul de contrôle n'a PAS pu utiliser
/// l'ELO de T₀ et a donc lu l'ELO courant.
/// · instantané antérieur à la conservation de l'ELO (rien n'est reconstitué) ;
const String kMotifEloT0NonConserve = 'elo_t0_non_conserve';

/// · ELO conservé incohérent avec le critère ELO figé dans l'empreinte ;
const String kMotifEloT0Incoherent = 'elo_t0_incoherent';

/// · ELO conservé pour une partie seulement du champ contrôlé.
const String kMotifEloT0Partiel = 'elo_t0_partiel';
''','constantes')
a='''    final brutsParNumero = <String, double>{};
    final criteresParNumero = <String, ScoresCriteres>{};
    for (final p in partants) {
      final prise = p.copyWith('''
s=sub(s,a,'''    // ★ FS-04 : l'ELO porté par chaque partant AU MOMENT du calcul de B.
    //   C'est la valeur que `_calculerScoreBrutEtCriteres` lit ci-dessous
    //   (`p.scoreElo`) : elle est relevée, jamais relue dans `EloService`.
    final eloT0 = <EloFigeT0>[
      for (final p in partants)
        EloFigeT0(
          numero: p.numero,
          rating: p.eloRating,
          nbCourses: p.eloNbCourses,
          variationMois: p.eloVariationMois,
        ),
    ]..sort((a, b) => a.numero.compareTo(b.numero));

'''+a,'capture1')
s=sub(s,'''        parametres: sansEmpreinte.parametres,
        bruts: sansEmpreinte.bruts,
        normalises: sansEmpreinte.normalises,
      ),''','''        parametres: sansEmpreinte.parametres,
        bruts: sansEmpreinte.bruts,
        normalises: sansEmpreinte.normalises,
        // ★ FS-04 : hors empreinte (voir `EloFigeT0`).
        eloT0: eloT0,
      ),''','capture2')
a='''    final partantsEnrichis = <ZtPartant>[
      for (final p in EloService.instance
          .enrichirAvecElo(course.partants, discipline: course.type))
        p.copyWith(
'''
s=sub(s,a,'''    // ★ FS-04 (12/12/2026) — L'ELO DU CONTRÔLE EST CELUI DE T₀.
    //
    //   Avant : seul `EloService.enrichirAvecElo` alimentait le calcul, donc
    //   l'ELO COURANT. Une arrivée enregistrée entre T₀ et t entrait dans
    //   `C(t) − B` (mesuré : 0,7134) alors qu'aucune donnée PMU n'avait
    //   changé ; en rejeu, le garde-fou de reproductibilité se déclenchait.
    //
    //   Désormais : quand l'instantané conserve l'ELO utilisé à T₀ (`eloT0`),
    //   c'est lui qui est injecté. `enrichirAvecElo` reste appelé — mécanisme
    //   de production, inchangé — et sert pour tout numéro sans valeur
    //   conservée.
    //
    //   ⚠️ CONTRÔLE D'INTÉGRITÉ : `eloT0` est hors empreinte. Il n'est admis
    //      que si le critère ELO qu'il produit est EXACTEMENT celui figé dans
    //      `bruts[].criteres.elo` (qui est dans l'empreinte). Sinon il est
    //      écarté EN BLOC et le résultat le déclare (`eloFige == false`).
    //   ⚠️ INSTANTANÉ HISTORIQUE (sans `eloT0`) : rien n'est reconstitué. Le
    //      comportement antérieur s'applique et `eloFige == false` le dit.
    //   ⚠️ `EloService` n'est ni écrit ni gelé : il continue d'apprendre.
    //   ⚠️ Aucune formule n'est touchée : seule la DONNÉE d'entrée du critère
    //      ELO change de provenance, de « courante » à « celle de T₀ ».
    final criteresFigesPourElo = <String, double>{
      for (final b in instantane.bruts) b.numero: b.criteres.elo,
    };
    var eloFigeParNumero = <String, EloFigeT0>{
      for (final e in instantane.eloT0 ?? const <EloFigeT0>[]) e.numero: e,
    };
    String? motifEloNonFige;
    if (instantane.eloT0 == null) {
      motifEloNonFige = kMotifEloT0NonConserve;
    } else {
      for (final p in course.partants) {
        final attendu = criteresFigesPourElo[p.numero];
        if (attendu == null) continue; // numéro absent de l'instantané
        final e = eloFigeParNumero[p.numero];
        if (e == null) {
          motifEloNonFige = kMotifEloT0Partiel;
          break;
        }
        if (p.copyWith(eloRating: e.rating).scoreElo != attendu) {
          motifEloNonFige = kMotifEloT0Incoherent;
          break;
        }
      }
      // Tout ou rien : un ELO de T₀ incomplet ou incohérent n'est utilisé
      // pour AUCUN partant, sinon le champ mêlerait deux états de l'ELO.
      if (motifEloNonFige != null) eloFigeParNumero = <String, EloFigeT0>{};
    }

'''+a+'''          // `copyWith(null)` conserve la valeur enrichie : sans ELO de T₀
          // admis, l'ELO de production reste en place, sans valeur inventée.
          eloRating: eloFigeParNumero[p.numero]?.rating,
          eloNbCourses: eloFigeParNumero[p.numero]?.nbCourses,
          eloVariationMois: eloFigeParNumero[p.numero]?.variationMois,
''','controle')
a='''  final Map<String, MouvementAdmissibleR>? mouvCoteAdmissibilite;

  const ResultatControleT0({'''
s=sub(s,a,'''  final Map<String, MouvementAdmissibleR>? mouvCoteAdmissibilite;

  /// ★ FS-04 — `null` si l'ELO du calcul est celui conservé à T₀ pour tout
  /// le champ contrôlé ; sinon le motif pour lequel l'ELO COURANT a servi
  /// (`kMotifEloT0NonConserve`, `kMotifEloT0Incoherent`, `kMotifEloT0Partiel`).
  /// Dans ce second cas, `differentiel` peut contenir un effet de
  /// l'apprentissage ELO, et pas seulement des faits de la course.
  final String? motifEloNonFige;

  /// Vrai si l'ELO du calcul est celui de T₀ pour tout le champ contrôlé.
  bool get eloFige => motifEloNonFige == null;

  const ResultatControleT0({''','resultat1')
s=sub(s,'''    this.motif,
    this.mouvCoteAdmissibilite,
  });
''','''    this.motif,
    this.mouvCoteAdmissibilite,
    this.motifEloNonFige,
  });
''','resultat2')
s=sub(s,'''          mode == ModeControleT0.actualisation ? mouvCoteAdmissibilite : null,
    );
  }
''','''          mode == ModeControleT0.actualisation ? mouvCoteAdmissibilite : null,
      motifEloNonFige: motifEloNonFige,
    );
  }
''','retour')
out[p]=s

# ───────────── persistance_actualisation_t0.dart : la preuve voyage avec B
p='lib/services/persistance_actualisation_t0.dart'; s=rd(p)
s=sub(s,'''      'libelle_rang1': controle.libelleRang1,
      'empreinte_a': a.empreinte,
    };''','''      'libelle_rang1': controle.libelleRang1,
      'empreinte_a': a.empreinte,
      // ★ FS-04 : l'état B dit lui-même avec quel ELO il a été calculé.
      //   Hors signature d'évolution (`_signatureDuContenu` ne lit pas ces
      //   clés) : la provenance de l'ELO n'est pas une évolution du pronostic.
      'elo_fige': controle.eloFige,
      if (controle.motifEloNonFige != null)
        'motif_elo_non_fige': controle.motifEloNonFige,
    };''','contenu')
out[p]=s

for p,s in out.items(): open(R+p,'w',encoding='utf-8').write(s)
print('OK',len(out),'fichiers')
