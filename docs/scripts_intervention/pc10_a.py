# PC-10 (BL2-A12 / BL2-A19) : le ROI ne chiffre plus que ce qui peut l'être
# sur une cote (Simple Gagnant) et le dit. Aucune règle de réussite touchée.
import sys
R = '/home/user/flutter_app/'
F = {}; ops = []
def load(rel): F[rel] = open(R + rel, encoding='utf-8').read()
def sub(rel, old, new, n=None):
    c = F[rel].count(old)
    bon = (c >= 1) if n is None else (c == n)
    ops.append((rel.split('/')[-1], old[:54].replace('\n', ' '), c, n, bon))
    if not bon: return False
    F[rel] = F[rel].replace(old, new); return True
ok = True

m = 'lib/models/roi_value_models.dart'; load(m)
ok &= sub(m, """  final double coteMoyenneGagnants; // moyenne des cotes gagnantes
""", """  final double coteMoyenneGagnants; // moyenne des cotes gagnantes

  /// ★ É10 renforcée / PC-10 (BL2-A12) — paris dont le retour peut être
  /// ESTIMÉ sur une cote : les Simple Gagnant seulement. [retours], [gainNet]
  /// et [roi] ne portent QUE sur eux. [mises] garde son sens historique (une
  /// mise virtuelle de 1 € par pari, tous types) et n'est PAS la base du ROI :
  /// la base est [misesChiffrables].
  final int    nbParisChiffrables;
  final double misesChiffrables;

  /// Faux quand aucun pari du périmètre n'est chiffrable : [roi] et [gainNet]
  /// valent alors 0 par convention et ne doivent pas être affichés.
  bool get roiChiffrable => nbParisChiffrables > 0;
""", 1)
ok &= sub(m, """    required this.coteMoyenneGagnants,
  });
""", """    required this.coteMoyenneGagnants,
    this.nbParisChiffrables = 0,
    this.misesChiffrables = 0,
  });
""", 1)
ok &= sub(m, "  final double   retour;       // cote si gagné, 0 sinon\n",
             "  final double?  retour;       // ★ PC-10 : cote si gagné, 0 sinon ; null si le type n'est pas chiffrable sur cote\n", 1)
F[m] += '''
// ─── ★ É10 renforcée / PC-10 (BL2-A12) — ce qui est chiffrable sur une cote ──
//
// AVANT : `retours += cote du favori` pour TOUS les types de pari. Un Simple
// Placé, un Couplé, un Tiercé gagnés étaient crédités de la cote GAGNANT du
// favori, qui n'a aucun rapport avec leur dividende. Le ROI et le gain net
// affichés hors Simple Gagnant n'avaient pas de sens financier.
//
// APRÈS : seul le Simple Gagnant est chiffré, et il l'est comme une
// ESTIMATION (la cote lue avant la course n'est pas le rapport définitif).
// Les autres types gardent leur décompte gagnés / perdus et leur taux de
// réussite ; leur montant est déclaré « non chiffrable ».
//
// NON FAIT ICI : le branchement sur les rapports officiels
// (`finance_simulateur_officiel.dart`), qui chiffrerait tous les types.

/// Vrai si le retour d'un pari de ce type peut être estimé par la cote du
/// cheval joué.
bool estTypeChiffrableSurCote(String? typePari) => typePari == 'Simple Gagnant';

String libelleRoiEstime(RoiSummary s) => s.roiChiffrable
    ? '${s.roi >= 0 ? '+' : ''}${s.roi.toStringAsFixed(1)}%'
    : 'non chiffrable';

String libelleGainNetEstime(RoiSummary s) => s.roiChiffrable
    ? '${s.gainNet >= 0 ? '+' : ''}${s.gainNet.toStringAsFixed(2)} €'
    : 'non chiffrable';

const String kMentionRoiEstime =
    "ROI et gain net ESTIMÉS, sur les Simple Gagnant seulement : retour = cote "
    "du cheval lue avant la course, qui n'est pas le rapport définitif. Les "
    "autres types de pari (Placé, Gagnant+Placé, Couplé, Tiercé, Quarté+, "
    "Quinté+) ne sont pas chiffrés : leur rapport ne se déduit pas d'une cote. "
    "Leur taux de réussite reste affiché.";
'''

s = 'lib/services/roi_value_service.dart'; load(s)
ok &= sub(s, "    double sommeCoteG = 0;\n", """    double sommeCoteG = 0;
    // ★ PC-10 (BL2-A12) : base du ROI = paris chiffrables sur cote seulement.
    int    nbChiffrables    = 0;
    double misesChiffrables = 0;
""", 1)
ok &= sub(s, """      nbParisRoi++;
      mises += 1.0;

      final gagne = _estBon(p);
      if (gagne) {
        gagnants++;
        retours    += cote;
""", """      nbParisRoi++;
      mises += 1.0;
      // ★ PC-10 (BL2-A12) : la cote GAGNANT du favori n'est le retour que d'un
      //   Simple Gagnant. Pour les autres types, le pari est compté (gagné /
      //   perdu, taux de réussite) mais AUCUN montant n'est fabriqué.
      final chiffrable = estTypeChiffrableSurCote(p.typePariConseille);
      if (chiffrable) {
        nbChiffrables++;
        misesChiffrables += 1.0;
      }

      final gagne = _estBon(p);
      if (gagne) {
        gagnants++;
        if (chiffrable) retours += cote;
""", 1)
ok &= sub(s, """    final gainNet = retours - mises;
    final roi     = mises == 0 ? 0.0 : (gainNet / mises) * 100.0;
""", """    final gainNet = retours - misesChiffrables;
    final roi     = misesChiffrables == 0
        ? 0.0
        : (gainNet / misesChiffrables) * 100.0;
""", 1)
ok &= sub(s, "      mises:                mises,\n",
             "      mises:                mises,\n      nbParisChiffrables:   nbChiffrables,\n      misesChiffrables:     misesChiffrables,\n", 1)
ok &= sub(s, "        retour:      gagne ? cote : 0.0,\n", """        // ★ PC-10 : pas de « retour » en euros hors Simple Gagnant.
        retour:      !estTypeChiffrableSurCote(p.typePariConseille)
            ? null
            : (gagne ? cote : 0.0),
""", 1)

E1 = "'${s.roi >= 0 ? '+' : ''}${s.roi.toStringAsFixed(1)}%'"
E2 = "'${s.gainNet >= 0 ? '+' : ''}${s.gainNet.toStringAsFixed(2)} €'"
E3 = "'Gain net : ${s.gainNet >= 0 ? '+' : ''}${s.gainNet.toStringAsFixed(2)} €'"
N1 = "'Seuls les pronostics avec cote PMU disponible sont inclus.'"
N2 = "'Seuls les types avec cote PMU disponible sont inclus dans le ROI.'"
RET = "_kv('Retour', '+${v.retour.toStringAsFixed(2)} €', couleur),"
RETN = "_kv('Retour estimé', v.retour == null ? 'non chiffrable' : '+${v.retour!.toStringAsFixed(2)} €', couleur),"
for rel, attendus in [
    ('lib/widgets/roi/roi_tab_global.dart', dict(E1=2, E2=1, N1=1, G=1, S=1)),
    ('lib/widgets/roi/roi_tab_type_pari.dart', dict(E1=1, E3=1, N2=1)),
    ('lib/widgets/roi/roi_tab_value.dart', dict(RET=1)),
    ('lib/screens/roi_value_screen.dart', dict(E1=None, E2=None, E3=None, N1=None, N2=None, G=None, S=None, RET=None)),
]:
    load(rel)
    if 'E3' in attendus: ok &= sub(rel, E3, "'Gain net estimé : ${libelleGainNetEstime(s)}'", attendus['E3'])
    if 'E1' in attendus: ok &= sub(rel, E1, "libelleRoiEstime(s)", attendus['E1'])
    if 'E2' in attendus: ok &= sub(rel, E2, "libelleGainNetEstime(s)", attendus['E2'])
    if 'N1' in attendus: ok &= sub(rel, N1, r"'Seuls les pronostics avec cote PMU disponible sont inclus.\n$kMentionRoiEstime'", attendus['N1'])
    if 'N2' in attendus: ok &= sub(rel, N2, r"'Seuls les types avec cote PMU disponible sont inclus.\n$kMentionRoiEstime'", attendus['N2'])
    if 'G' in attendus: ok &= sub(rel, "'ROI global'", "'ROI estimé sur cote'", attendus['G'])
    if 'S' in attendus: ok &= sub(rel, "_stat('Gain net',", "_stat('Gain net estimé',", attendus['S'])
    if 'RET' in attendus: ok &= sub(rel, RET, RETN, attendus['RET'])

t = 'test/v41_a44_abstention_stats_test.dart'; load(t)
ok &= sub(t, "  test('A4-4-T9 — ROI : formules de rentabilité inchangées', () async {\n", """  // ★ É10 renforcée / PC-10 — ANCIEN ATTENDU CORRIGÉ (BL2-A19).
  //
  //   Ce test s'intitulait « formules de rentabilité inchangées » et exigeait
  //   qu'un TIERCÉ gagné rapporte 3,4 € pour 1 € : la cote GAGNANT du favori.
  //   Il verrouillait l'anomalie BL2-A12 comme une règle métier (constat
  //   BL2-A19 de l'audit du BLOC 2). Un Tiercé paie un dividende mutualisé
  //   sans rapport avec cette cote : l'attendu était faux, il n'est pas
  //   « adapté pour passer ».
  //
  //   Ce qui est CONSERVÉ à l'identique : décomptes, mises, taux de réussite.
  //   Ce qui change : plus aucun montant pour un type non chiffrable sur cote.
  //   La formule elle-même (retour = cote, ROI = gain / mises) est vérifiée,
  //   inchangée, sur le Simple Gagnant par A4-4-T9b ci-dessous.
  test('A4-4-T9 — ROI : un Tiercé et un Quinté+ ne sont pas chiffrés sur la '
      'cote du favori', () async {
""", 1)
ok &= sub(t, """    expect(res.retours, closeTo(3.4, 0.0001));
    expect(res.gainNet, closeTo(1.4, 0.0001));
    expect(res.roi, closeTo(70.0, 0.0001)); // (3.4-2)/2*100
    expect(res.tauxReussite, closeTo(50.0, 0.0001));
  });
""", """    expect(res.tauxReussite, closeTo(50.0, 0.0001));
    // Aucun montant : ni retour, ni gain, ni ROI.
    expect(res.nbParisChiffrables, 0);
    expect(res.misesChiffrables, 0.0);
    expect(res.roiChiffrable, isFalse);
    expect(res.retours, 0.0,
        reason: 'la cote Gagnant du favori n\\'est pas le dividende d\\'un Tiercé');
    expect(libelleRoiEstime(res), 'non chiffrable');
    expect(libelleGainNetEstime(res), 'non chiffrable');
  });

  test('A4-4-T9b — ROI : formule inchangée sur le Simple Gagnant', () async {
    final jour = DateTime.now().subtract(const Duration(days: 3));
    await amorcer(<IaPronostic>[
      // Gagnant : cote 3.4 → retour estimé 3.4
      faireProno(
          cle: 'R1C1_${_ddmmyyyy(jour)}',
          jour: jour,
          typePari: 'Simple Gagnant',
          gagnant: true),
      // Perdant : mise perdue
      faireProno(
          cle: 'R1C2_${_ddmmyyyy(jour)}',
          jour: jour,
          typePari: 'Simple Gagnant',
          gagnant: false),
      // Tiercé gagné sur la même période : compté, jamais chiffré.
      faireProno(
          cle: 'R1C3_${_ddmmyyyy(jour)}',
          jour: jour,
          typePari: 'Tiercé',
          gagnant: true),
    ]);

    final res =
        RoiValueService.instance.calculerResume(const RoiValueFilters());

    expect(res.nbParisRoi, 3);
    expect(res.gagnants, 2);
    expect(res.perdants, 1);
    expect(res.nbParisChiffrables, 2);
    expect(res.misesChiffrables, 2.0);
    expect(res.retours, closeTo(3.4, 0.0001));
    expect(res.gainNet, closeTo(1.4, 0.0001));
    expect(res.roi, closeTo(70.0, 0.0001)); // (3.4-2)/2*100
    expect(libelleRoiEstime(res), '+70.0%');
    expect(libelleGainNetEstime(res), '+1.40 €');

    // Par type : le Tiercé a un taux de réussite, pas de ROI.
    final parType = {
      for (final g
          in RoiValueService.instance.roiParTypePari(const RoiValueFilters()))
        g.label: g.summary
    };
    expect(parType['Tiercé']!.gagnants, 1);
    expect(parType['Tiercé']!.roiChiffrable, isFalse);
    expect(parType['Simple Gagnant']!.roi, closeTo(70.0, 0.0001));

    // Value : pas de « retour » en euros hors Simple Gagnant.
    for (final v
        in RoiValueService.instance.detecterValue(const RoiValueFilters())) {
      if (v.typePari != 'Simple Gagnant') expect(v.retour, isNull);
    }
  });
""", 1)

for o in ops:
    print(('OK ' if o[4] else 'KO ') + f"{o[2]}/{'≥1' if o[3] is None else o[3]}  {o[0]:30s} {o[1]}")
if not ok: print('AUCUNE ÉCRITURE'); sys.exit(1)
for rel, c in F.items(): open(R + rel, 'w', encoding='utf-8').write(c)
print('ÉCRIT', len(F), 'fichiers')
