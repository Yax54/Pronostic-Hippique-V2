# PC-10 second temps — lecture SYNCHRONE du seul stockage par la chaîne officielle.
# Aucune règle financière ajoutée : mêmes règles de serviabilité, mêmes
# constructions de ticket, même moteur. Ancres comptées ; aucune écriture si une manque.
import sys
R = '/home/user/flutter_app/'
ops = []; F = {}
def sub(s, a, b, n=1, nom=''):
    c = s.count(a); ops.append((nom or a[:40].replace('\n', ' '), c, n))
    return s.replace(a, b) if c == n else s

# ── 1. chaine_financiere_officielle.dart ────────────────────────────────────
p = 'lib/services/chaine_financiere_officielle.dart'
s = open(R + p, encoding='utf-8').read()

s = sub(s, '''  final bool localeServiable = locale != null &&
      locale.estExploitable &&
      !locale.estProvisoire &&
      !locale.estDefinitiveInconnue;
''', '''  final bool localeServiable =
      locale != null && entreeOfficielleServiable(locale);
''', nom='regle serviable')

debut = "  if (!autoriserReseau) {\n    if (locale != null && locale.estProvisoire) {"
fin = "      servieDepuisStockage: locale != null,\n    );\n  }\n\n  // ── Une seule tentative réseau"
i, j = s.find(debut), s.find(fin)
ops.append(('bloc sans reseau', int(i >= 0 and j > i and s.count(debut) == 1 and s.count(fin) == 1), 1))
if i >= 0 and j > i:
    j2 = j + len("      servieDepuisStockage: locale != null,\n    );\n  }\n")
    bloc = s[i:j2]
    corps = bloc[len("  if (!autoriserReseau) {\n"):-len("  }\n")]
    corps = '\n'.join(l[2:] if l.startswith('  ') else l for l in corps.split('\n'))
    s = s[:i] + "  if (!autoriserReseau) {\n    return _absenceSansReseau(identite, locale);\n  }\n" + s[j2:]
    ajout = '''
/// ★ É10 renforcée / PC-10 — la règle « servable depuis le stockage », nommée.
///
/// C'est EXACTEMENT l'expression qu'utilisait [obtenirResultatOfficiel] :
/// exploitable, non provisoire, et dont le caractère définitif a été obtenu.
/// Elle est nommée pour être partagée avec la lecture synchrone
/// [lireResultatOfficielConserve] : une seule règle, deux lecteurs.
bool entreeOfficielleServiable(EntreeResultatOfficiel e) =>
    e.estExploitable && !e.estProvisoire && !e.estDefinitiveInconnue;

/// Cause rendue quand le stockage ne suffit pas et que le réseau n'est pas
/// sollicité. Corps déplacé tel quel depuis [obtenirResultatOfficiel].
RecuperationOfficielle _absenceSansReseau(
  IdentiteCoursePmu identite,
  EntreeResultatOfficiel? locale,
) {
''' + corps + '''}

/// ★ É10 renforcée / PC-10 — lecture SYNCHRONE du SEUL stockage.
///
/// Aucun réseau, aucune écriture, aucun `await` : utilisable dans un calcul
/// d'affichage (ROI, Laboratoire). Le dépôt doit avoir été chargé
/// (`ResultatOfficielRepository.instance.charger()`), sinon la réponse est
/// « absente » — jamais une perte.
RecuperationOfficielle lireResultatOfficielConserve(
    IdentiteCoursePmu identite) {
  if (!identite.estValide) {
    return RecuperationOfficielle.absente(
      CauseNonDetermination.identiteIndeterminable,
      'identité de course invalide : date, réunion et course sont requises',
    );
  }
  final repo = ResultatOfficielRepository.instance;
  if (!repo.estCharge) {
    return RecuperationOfficielle.absente(
      CauseNonDetermination.resultatAbsentSansRecuperation,
      'dépôt des résultats officiels non chargé : aucune lecture possible',
    );
  }
  final locale = repo.entreePourIdentite(identite);
  if (locale != null && entreeOfficielleServiable(locale)) {
    return RecuperationOfficielle.disponible(
      _versResultatOfficiel(locale),
      servieDepuisStockage: true,
    );
  }
  return _absenceSansReseau(identite, locale);
}
'''
    a = "\n/// Traduit une entrée persistée vers le contrat de la chaîne officielle."
    s = sub(s, a, ajout + a, nom='insertion lecture conservee')

# Constructions de ticket : déplacées telles quelles dans deux fonctions nommées.
s = sub(s, '''    construireTicket: () {
      if (!(mise > 0)) {
        return ResultatConstructionTicket.refus(
          'mise nulle ou négative : aucun gain ne peut être fondé dessus',
        );
      }
      if (numerosJoues.isEmpty) {
        return ResultatConstructionTicket.refus(
          'aucun numéro joué',
        );
      }
      return ResultatConstructionTicket.ok(
        TicketAGainResoudre.ticketSimple(
          libelleTypePari: libelleTypePari,
          numerosJoues: numerosJoues,
          mise: mise,
        ),
      );
    },
  );
}
''', '''    construireTicket: () => _construireTicketSimple(
      libelleTypePari: libelleTypePari,
      numerosJoues: numerosJoues,
      mise: mise,
    ),
  );
}

ResultatConstructionTicket _construireTicketSimple({
  required String libelleTypePari,
  required List<int> numerosJoues,
  required double mise,
}) {
  if (!(mise > 0)) {
    return ResultatConstructionTicket.refus(
      'mise nulle ou négative : aucun gain ne peut être fondé dessus',
    );
  }
  if (numerosJoues.isEmpty) {
    return ResultatConstructionTicket.refus(
      'aucun numéro joué',
    );
  }
  return ResultatConstructionTicket.ok(
    TicketAGainResoudre.ticketSimple(
      libelleTypePari: libelleTypePari,
      numerosJoues: numerosJoues,
      mise: mise,
    ),
  );
}

/// ★ PC-10 — même résolution que [resoudrePariSimule], sur le SEUL stockage,
/// de façon synchrone. Même ticket, même moteur, aucune règle propre.
ResolutionFinanciere resoudrePariSimuleConserve({
  required IdentiteCoursePmu identite,
  required String libelleTypePari,
  required List<int> numerosJoues,
  required double mise,
}) =>
    _resoudreConserve(
      identite: identite,
      ticket: _construireTicketSimple(
        libelleTypePari: libelleTypePari,
        numerosJoues: numerosJoues,
        mise: mise,
      ),
    );
''', nom='ticket simple')

s = sub(s, '''    construireTicket: () {
      if (!(miseGagnant > 0) || !(misePlace > 0)) {
        return ResultatConstructionTicket.refus(
          'Gagnant+Placé exige DEUX mises strictement positives : '
          'une mise agrégée ne permet pas de répartir le gain',
        );
      }
      return ResultatConstructionTicket.ok(
        TicketAGainResoudre.gagnantPlace(
          libelleTypePari: libelleTypePari,
          numerosJoues: numerosJoues,
          miseGagnant: miseGagnant,
          misePlace: misePlace,
        ),
      );
    },
  );
}
''', '''    construireTicket: () => _construireTicketGagnantPlace(
      libelleTypePari: libelleTypePari,
      numerosJoues: numerosJoues,
      miseGagnant: miseGagnant,
      misePlace: misePlace,
    ),
  );
}

ResultatConstructionTicket _construireTicketGagnantPlace({
  required String libelleTypePari,
  required List<int> numerosJoues,
  required double miseGagnant,
  required double misePlace,
}) {
  if (!(miseGagnant > 0) || !(misePlace > 0)) {
    return ResultatConstructionTicket.refus(
      'Gagnant+Placé exige DEUX mises strictement positives : '
      'une mise agrégée ne permet pas de répartir le gain',
    );
  }
  return ResultatConstructionTicket.ok(
    TicketAGainResoudre.gagnantPlace(
      libelleTypePari: libelleTypePari,
      numerosJoues: numerosJoues,
      miseGagnant: miseGagnant,
      misePlace: misePlace,
    ),
  );
}

/// ★ PC-10 — variante Gagnant+Placé sur le SEUL stockage, synchrone.
ResolutionFinanciere resoudrePariGagnantPlaceConserve({
  required IdentiteCoursePmu identite,
  required String libelleTypePari,
  required List<int> numerosJoues,
  required double miseGagnant,
  required double misePlace,
}) =>
    _resoudreConserve(
      identite: identite,
      ticket: _construireTicketGagnantPlace(
        libelleTypePari: libelleTypePari,
        numerosJoues: numerosJoues,
        miseGagnant: miseGagnant,
        misePlace: misePlace,
      ),
    );

ResolutionFinanciere _resoudreConserve({
  required IdentiteCoursePmu identite,
  required ResultatConstructionTicket ticket,
}) {
  if (!ticket.estExploitable) {
    return ResolutionFinanciere.nonDeterminee(
      cause: CauseNonDetermination.ticketNonConstructible,
      explication: ticket.motif!,
    );
  }
  return _conclure(ticket.ticket!, lireResultatOfficielConserve(identite));
}
''', nom='ticket gagnant place')

s = sub(s, '''  final recup = await obtenirResultatOfficiel(
    identite: identite,
    autoriserReseau: autoriserReseau,
  );
  if (!recup.estDisponible) {''', '''  final recup = await obtenirResultatOfficiel(
    identite: identite,
    autoriserReseau: autoriserReseau,
  );
  return _conclure(ticket.ticket!, recup);
}

/// Seconde moitié de [_resoudre], déplacée telle quelle pour être partagée
/// avec la lecture synchrone : une récupération + un ticket → une résolution.
ResolutionFinanciere _conclure(
  TicketAGainResoudre ticketAResoudre,
  RecuperationOfficielle recup,
) {
  if (!recup.estDisponible) {''', nom='coupe _resoudre')
s = sub(s, '''  final verdict = resoudreGainTicketDepuisDonnees(
    ticket: ticket.ticket!,
    resultat: resultat,
  );

  if (verdict.estNonDetermine) {
    return ResolutionFinanciere.nonDeterminee(
      cause: CauseNonDetermination.rapportsAbsents,''', '''  final verdict = resoudreGainTicketDepuisDonnees(
    ticket: ticketAResoudre,
    resultat: resultat,
  );

  if (verdict.estNonDetermine) {
    return ResolutionFinanciere.nonDeterminee(
      cause: CauseNonDetermination.rapportsAbsents,''', nom='ticket dans _conclure')
F[p] = s

# ── 2. finance_simulateur_officiel.dart ─────────────────────────────────────
p = 'lib/services/finance_simulateur_officiel.dart'
s = open(R + p, encoding='utf-8').read()
s = sub(s, '''  /// Nombre de numéros attendus pour un type de pari.
  ///
  /// Aligné sur `tailleCombinaisonAttendue` du moteur : on ne devine pas.''', '''  // ═════════════════════════════════════════════════════════════════════
  //  ★ É10 renforcée / PC-10 — LECTURE DU SEUL STOCKAGE, SYNCHRONE
  //
  //  Même chaîne, même moteur, mêmes conventions de signe que [simulerPari]
  //  et [simulerGagnantPlace] ; seule différence : aucun réseau, aucun
  //  `await`. Un pari dont le résultat officiel n'est pas conservé est
  //  INDÉTERMINÉ — jamais perdu. Le dépôt doit avoir été chargé.
  // ═════════════════════════════════════════════════════════════════════

  /// Variante synchrone de [simulerPari], servie par le seul stockage.
  static ResultatFinancierSimule simulerPariConserve({
    required String courseKey,
    required String typePari,
    required List<int> numerosJoues,
    required double mise,
  }) {
    final identite = IdentiteCoursePmu.depuisCourseKey(courseKey);
    if (identite == null || !identite.estValide) {
      return ResultatFinancierSimule(
        courseKey: courseKey,
        typePari: typePari,
        numerosJoues: numerosJoues,
        mise: mise,
        sort: SortPariSimule.nonDeterminee,
        motifIndetermination:
            'identité de course indéterminable depuis « $courseKey »',
      );
    }
    return _depuisResolution(
      resoudrePariSimuleConserve(
        identite: identite,
        libelleTypePari: typePari,
        numerosJoues: numerosJoues,
        mise: mise,
      ),
      courseKey: courseKey,
      typePari: typePari,
      numerosJoues: numerosJoues,
      mise: mise,
    );
  }

  /// Variante synchrone de [simulerGagnantPlace] : deux mises distinctes.
  static ResultatFinancierSimule simulerGagnantPlaceConserve({
    required String courseKey,
    required int numero,
    required double miseGagnant,
    required double misePlace,
  }) {
    final miseTotale = miseGagnant + misePlace;
    final identite = IdentiteCoursePmu.depuisCourseKey(courseKey);
    if (identite == null || !identite.estValide) {
      return ResultatFinancierSimule(
        courseKey: courseKey,
        typePari: 'Gagnant+Placé',
        numerosJoues: <int>[numero],
        mise: miseTotale,
        sort: SortPariSimule.nonDeterminee,
        motifIndetermination:
            'identité de course indéterminable depuis « $courseKey »',
      );
    }
    return _depuisResolution(
      resoudrePariGagnantPlaceConserve(
        identite: identite,
        libelleTypePari: 'Gagnant+Placé',
        numerosJoues: <int>[numero],
        miseGagnant: miseGagnant,
        misePlace: misePlace,
      ),
      courseKey: courseKey,
      typePari: 'Gagnant+Placé',
      numerosJoues: <int>[numero],
      mise: miseTotale,
    );
  }

  /// Transporte une résolution de la chaîne, sans retouche : mêmes champs et
  /// mêmes conventions que la fin de [simulerPari].
  static ResultatFinancierSimule _depuisResolution(
    ResolutionFinanciere resolution, {
    required String courseKey,
    required String typePari,
    required List<int> numerosJoues,
    required double mise,
  }) {
    if (resolution.estNonDeterminee) {
      return ResultatFinancierSimule(
        courseKey: courseKey,
        typePari: typePari,
        numerosJoues: numerosJoues,
        mise: mise,
        sort: SortPariSimule.nonDeterminee,
        motifIndetermination: resolution.explication,
        servieDepuisStockage: resolution.servieDepuisStockage,
      );
    }
    final gain = resolution.gain;
    final remb = resolution.remboursement ?? 0.0;
    return ResultatFinancierSimule(
      courseKey: courseKey,
      typePari: typePari,
      numerosJoues: numerosJoues,
      mise: mise,
      sort: _sortDepuisResolution(resolution),
      gain: gain,
      remboursement: remb,
      resultatNet: (gain ?? 0.0) + remb - mise,
      servieDepuisStockage: resolution.servieDepuisStockage,
    );
  }

  /// Nombre de numéros attendus pour un type de pari.
  ///
  /// Aligné sur `tailleCombinaisonAttendue` du moteur : on ne devine pas.''', nom='simulateur synchrone')
F[p] = s

for o in ops: print(o)
if any(c != n for _, c, n in ops):
    print('AUCUNE ÉCRITURE'); sys.exit(1)
for p, s in F.items(): open(R + p, 'w', encoding='utf-8').write(s)
print('ÉCRIT', list(F))
