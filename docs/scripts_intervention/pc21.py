import sys
R='/home/user/flutter_app/'
out={}
def rd(p): return open(R+p,encoding='utf-8').read()
def sub(s,anc,new,nom,n=1):
    if s.count(anc)!=n:
        print('ANCRE KO',nom,s.count(anc)); sys.exit(1)
    return s.replace(anc,new)

# ═════════════ instantane_t0.dart
p='lib/services/instantane_t0.dart'; s=rd(p)
s=sub(s,'class ScoreNormaliseT0 {',r'''/// ★ PC-21 (12/12/2026) — provenance des cotes conservées : le champ `cote`
/// du partant, tel que le programme l'a fourni au calcul.
const String kProvenanceCoteProgramme = 'programme (ZtPartant.cote)';

/// ★ PC-21 — LA COTE AUTHENTIQUEMENT CONSOMMÉE PAR LE CALCUL, PAR PARTANT.
///
/// DÉFAUT : la cote n'était conservée nulle part comme donnée. À T₀ elle ne
/// se retrouvait que par inversion de la note du critère cote, et seulement
/// sous 20,8 ; à T−10 elle n'était pas retrouvable. Aucune étude « l'IA
/// apporte-t-elle quelque chose au-delà du marché » n'était donc possible.
///
/// CE QUI EST CONSERVÉ : le TEXTE de la cote, exactement tel que le calcul
/// l'a lu (`p.cote`) — ni converti, ni arrondi, ni complété. Une cote absente
/// reste la chaîne vide : c'est ce que le calcul a consommé.
///
/// ⚠️ HORS EMPREINTE : `calculerEmpreinte` n'est pas modifiée, les empreintes
///    historiques restent valides. La concordance avec le calcul reste
///    vérifiable : la note que ce texte produit doit être celle figée dans
///    `bruts[].criteres.cote`, qui est dans l'empreinte
///    (`IaPronosticEngine.cotesT0Coherentes`).
/// ⚠️ INSTANT : celui où le calcul a consommé la cote (T₀). L'heure à
///    laquelle la source l'a publiée n'est pas portée par le partant ; elle
///    n'est donc PAS conservée, et elle n'est pas inventée.
/// ⚠️ Un instantané antérieur n'a pas de cote conservée : rien n'est
///    reconstitué, pas même par inversion de la note.
class CoteT0 {
  final String numero;

  /// Texte de la cote tel que consommé par le calcul.
  final String texte;

  const CoteT0({required this.numero, required this.texte});

  Map<String, dynamic> toJson() =>
      <String, dynamic>{'numero': numero, 'cote': texte};

  static CoteT0? lire(Object? brut) {
    if (brut is! Map) return null;
    final Object? n = brut['numero'];
    final Object? c = brut['cote'];
    if (n is! String || n.isEmpty || c is! String) return null;
    return CoteT0(numero: n, texte: c);
  }
}

class ScoreNormaliseT0 {''','classe')
a='''  final List<EloFigeT0>? eloT0;
'''
s=sub(s,a,a+'''
  /// ★ PC-21 — cotes consommées à T₀, par partant. `null` pour un instantané
  /// antérieur à cette conservation : rien n'est reconstitué.
  final List<CoteT0>? cotesT0;
''','champ')
s=sub(s,'''    this.eloT0,
  });''','''    this.eloT0,
    this.cotesT0,
  });''','ctor')
a='''          'elo_t0': eloT0!.map((e) => e.toJson()).toList(growable: false),
'''
s=sub(s,a,a+'''        // ★ PC-21 : même règle — clé ABSENTE quand rien n'a été conservé.
        if (cotesT0 != null)
          'cotes_t0': <String, dynamic>{
            'provenance': kProvenanceCoteProgramme,
            'instant': instantT0.toUtc().toIso8601String(),
            'valeurs':
                cotesT0!.map((e) => e.toJson()).toList(growable: false),
          },
''','toJson')
a='''      eloT0: _lireEloT0(j['elo_t0']),
    );
  }
'''
s=sub(s,a,'''      eloT0: _lireEloT0(j['elo_t0']),
      cotesT0: _lireCotesT0(j['cotes_t0']),
    );
  }

  /// ★ PC-21 — lecture TOUT OU RIEN : une entrée illisible ou un numéro
  /// répété rend l'ensemble indisponible (`null`).
  static List<CoteT0>? _lireCotesT0(Object? brut) {
    if (brut is! Map) return null;
    final Object? valeurs = brut['valeurs'];
    if (valeurs is! List) return null;
    final List<CoteT0> lues = <CoteT0>[];
    final Set<String> vus = <String>{};
    for (final Object? e in valeurs) {
      final CoteT0? v = CoteT0.lire(e);
      if (v == null || !vus.add(v.numero)) return null;
      lues.add(v);
    }
    return List<CoteT0>.unmodifiable(lues);
  }
''','fromJson')
out[p]=s

# ═════════════ ia_pronostic_engine.dart
p='lib/services/ia_pronostic_engine.dart'; s=rd(p)
a='''    final brutsParNumero = <String, double>{};
    final criteresParNumero = <String, ScoresCriteres>{};
    for (final p in partants) {
      final prise = p.copyWith('''
s=sub(s,a,'''    // ★ PC-21 : le TEXTE de la cote de chaque partant, tel que le calcul
    //   ci-dessous le lit (`_scoreCote(p.cote)`, `p.coteDecimale`).
    final cotesT0 = <CoteT0>[
      for (final p in partants) CoteT0(numero: p.numero, texte: p.cote),
    ]..sort((a, b) => a.numero.compareTo(b.numero));

'''+a,'capture1')
a='''        // ★ FS-04 : hors empreinte (voir `EloFigeT0`).
        eloT0: eloT0,
'''
s=sub(s,a,a+'''        // ★ PC-21 : hors empreinte (voir `CoteT0`).
        cotesT0: cotesT0,
''','capture2')
a='''  static ResultatControleT0 controlerCourseT0(
'''
s=sub(s,a,'''  /// ★ PC-21 — les cotes conservées dans [instantane] sont-elles CELLES QUE
  /// LE CALCUL A CONSOMMÉES ? Vrai si, pour chaque partant, la note que le
  /// texte conservé produit est exactement la note du critère cote figée dans
  /// l'empreinte. `null` si l'instantané ne conserve aucune cote.
  ///
  /// La note est calculée par la fonction de production (`_scoreCote`),
  /// appelée telle quelle : aucune formule n'est recopiée.
  static bool? cotesT0Coherentes(InstantaneT0 instantane) {
    final List<CoteT0>? cotes = instantane.cotesT0;
    if (cotes == null) return null;
    final Map<String, double> figes = <String, double>{
      for (final b in instantane.bruts) b.numero: b.criteres.cote,
    };
    if (cotes.length != figes.length) return false;
    for (final CoteT0 c in cotes) {
      final double? attendu = figes[c.numero];
      if (attendu == null || _scoreCote(c.texte) != attendu) return false;
    }
    return true;
  }

'''+a,'coherence')
a='''    // ── 4. Bruts C_i(t) et 19 critères, par la fonction de production.
'''
s=sub(s,a,'''    // ★ PC-21 : le texte de la cote de chaque partant RÉELLEMENT passé au
    //   calcul ci-dessous. Relevé sur les objets mêmes que la fonction de
    //   production reçoit : la cote conservée ne peut pas différer de la cote
    //   consommée.
    final cotesConsommees = <String, String>{
      for (final p in partantsEnrichis) p.numero: p.cote,
    };

'''+a,'controle')
a='''  bool get eloFige => motifEloNonFige == null;
'''
s=sub(s,a,a+'''
  /// ★ PC-21 — texte de la cote de chaque partant contrôlé, tel que ce calcul
  /// l'a consommé. `null` quand aucun calcul n'a eu lieu.
  final Map<String, String>? cotesConsommees;
''','resultat1')
s=sub(s,'''    this.motifEloNonFige,
  });''','''    this.motifEloNonFige,
    this.cotesConsommees,
  });''','resultat2')
s=sub(s,'''      motifEloNonFige: motifEloNonFige,
    );
  }
''','''      motifEloNonFige: motifEloNonFige,
      cotesConsommees: <String, String>{
        for (final n in numeros) n: cotesConsommees[n] ?? '',
      },
    );
  }
''','retour')
out[p]=s

# ═════════════ persistance_actualisation_t0.dart
p='lib/services/persistance_actualisation_t0.dart'; s=rd(p)
a='''      'elo_fige': controle.eloFige,
'''
s=sub(s,a,a+'''      // ★ PC-21 : les cotes que CE calcul a consommées, avec l'instant où
      //   il les a consommées et leur provenance. Hors signature d'évolution :
      //   `_signatureDuContenu` ne lit pas cette clé.
      if (controle.cotesConsommees != null)
        'cotes': <String, Object?>{
          'provenance': kProvenanceCoteProgramme,
          'instant': instantReference.toUtc().toIso8601String(),
          'valeurs': controle.cotesConsommees,
        },
''','contenu')
a='''      'elo_fige': c.eloFige,
'''
s=sub(s,a,a+'''      // ★ PC-21 : un contrôle sans évolution a lui aussi consommé des
      //   cotes ; elles sont gardées avec sa preuve.
      if (c.cotesConsommees != null) 'cotes': c.cotesConsommees,
''','preuve')
out[p]=s

for p,s in out.items(): open(R+p,'w',encoding='utf-8').write(s)
print('OK',len(out),'fichiers')
