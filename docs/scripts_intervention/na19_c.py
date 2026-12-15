# NA-19 : bet_bottom_sheet.dart — probabilités implicites du marché
# (renormalisées, Harville) à la place des « ~x % de réussite ».
# Aucun montant, aucune cote, aucune décision de cascade n'est modifié.
import sys
p = '/home/user/flutter_app/lib/widgets/bet_bottom_sheet.dart'
s = open(p, encoding='utf-8').read()
orig = s
ops = []
def sub(old, new, n=1):
    global s
    c = s.count(old)
    ops.append((old[:64].replace('\n', ' '), c, n))
    if c != n:
        return False
    s = s.replace(old, new)
    return True
ok = True

# 1. imports
ok &= sub("import '../services/ia_memory_service.dart';\n",
          "import '../services/ia_memory_service.dart';\n"
          "import '../services/probabilite_pari_marche.dart'; // ★ NA-19\n"
          "import '../utils/probabilites_marche.dart'; // ★ NA-19\n")

# 2. conseil : probabilité + libellé
ok &= sub("""        'probabilite': reco.coteDisponible
            ? _probabilitePourType(label, coteG, score)
            : null,
""", """        // ★ NA-19 : probabilité IMPLICITE DU MARCHÉ (en %), `null` si le
        //   champ ne permet pas de la calculer. Ce n'est pas une probabilité
        //   de l'IA : aucun score n'entre dans ce calcul.
        'probabilite': _probabiliteMarchePour(label).fraction == null
            ? null
            : _probabiliteMarchePour(label).fraction! * 100.0,
        'probabiliteLibelle': _probabiliteMarchePour(label).libelle,
""")
ok &= sub("""        'probabilite': null,
        'gainEstime': null,
        'coteDisponible': false,
""", """        'probabilite': null,
        'probabiliteLibelle': libelleProbabiliteMarche(null),
        'gainEstime': null,
        'coteDisponible': false,
""")

# 3. remplacement de _probabilitePourType / _coteToProbaPct
ok &= sub("""  double? _probabilitePourType(String type, double coteG, double score) {
    switch (type) {
      case 'Simple Gagnant':
        return _coteToProbaPct(coteG);
      case 'Simple Placé':
      case 'Couplé Placé':
        return (_coteToProbaPct(coteG) * 2.5).clamp(5, 85);
      case 'Gagnant+Placé':
        return (_coteToProbaPct(coteG) * 2.8).clamp(5, 85);
      case 'Couplé Gagnant':
        return (_coteToProbaPct(coteG) * 1.8).clamp(5.0, 80.0);
      case 'Tiercé':
        return GainCalculator.tierce(_mise, _getCotes3(), _nbPartants)
            .probabiliteEstimee;
      case 'Quarté+':
        return GainCalculator.quarte(_mise, _getCotes4(), _nbPartants)
            .probabiliteEstimee;
      case 'Quinté+':
        return GainCalculator.quinte(_mise, _getCotes5(), _nbPartants)
            .probabiliteEstimee;
      default:
        return null;
    }
  }

  double _coteToProbaPct(double cote) {
    if (cote <= 1) return 0;
    return (1 / cote * 100).clamp(1.0, 95.0);
  }
""", """  /// ★ É10 renforcée / NA-19 (PC-08) — chevaux sur lesquels porterait un pari
  /// de [type] dans l'état courant de la feuille : la sélection manuelle si
  /// elle existe, sinon le cheval choisi complété par les mieux classés de
  /// l'IA — la règle de `_numerosFinaux`, appliquée au type demandé.
  ///
  /// Liste vide ou trop courte ⇒ la probabilité sera « inconnue ».
  List<String> _numerosPourProbabilite(String type) {
    final requis = nbChevauxPourProbabilite(type);
    if (requis == null) return const <String>[];
    if (_modeManuel && _numerosManuelsSel.isNotEmpty) {
      final choisis = _numerosManuelsSel.toList()..sort();
      return choisis.take(requis).map((n) => n.toString()).toList();
    }
    final out = <String>[];
    final principal = _chevalSelectionne?.numero ?? '';
    if (principal.isNotEmpty) out.add(principal);
    for (final p in widget.course.partantsParRangIA) {
      if (out.length >= requis) break;
      if (!out.contains(p.numero)) out.add(p.numero);
    }
    return out.length > requis ? out.sublist(0, requis) : out;
  }

  /// ★ É10 renforcée / NA-19 (PC-08) — probabilité IMPLICITE DU MARCHÉ.
  ///
  /// AVANT : `1/cote` sans retrait du prélèvement, multiplié par des facteurs
  /// sans source (×2,5 ; ×2,8 ; ×1,8) et affiché « ~x % de réussite ».
  /// APRÈS : probabilités renormalisées sur le champ complet, paris à
  /// plusieurs chevaux par le modèle de Harville ; `null` (« inconnue ») dès
  /// qu'une cote du champ manque. Aucun score IA n'est utilisé.
  ProbabilitePariMarche _probabiliteMarchePour(String type) =>
      probabilitePariMarche(
        course: widget.course,
        typePari: type,
        numeros: _numerosPourProbabilite(type),
      );

  /// Type de pari de la feuille correspondant à une carte du calculateur.
  String _typeFeuillePour(TypePariCalc t) {
    switch (t) {
      case TypePariCalc.simpleGagnant:  return 'Simple Gagnant';
      case TypePariCalc.place:          return 'Simple Placé';
      case TypePariCalc.gagnantEtPlace: return 'Gagnant+Placé';
      case TypePariCalc.couple:         return 'Couplé Gagnant';
      case TypePariCalc.tierce:         return 'Tiercé';
      case TypePariCalc.quarte:         return 'Quarté+';
      case TypePariCalc.quinte:         return 'Quinté+';
    }
  }
""")

# 4. badge du conseil
ok &= sub("""                        probabilite == null
                            ? 'probabilité inconnue'
                            : '~${probabilite.toStringAsFixed(0)}% de réussite',
""", """                        probabiliteLibelle,
""")
ok &= sub("""    final double? probabilite = (conseil['probabilite'] as num?)?.toDouble();
""", """    final double? probabilite = (conseil['probabilite'] as num?)?.toDouble();
    // ★ NA-19 : libellé « marché ≈ x % » ou « probabilité inconnue » ; jamais
    //   « de réussite », qui présentait une cote comme une prévision.
    final String probabiliteLibelle =
        conseil['probabiliteLibelle'] as String? ?? libelleProbabiliteMarche(null);
""")

# 5. carte du calculateur
ok &= sub("""    final probColor = r.probabiliteEstimee >= 30
        ? _green
        : r.probabiliteEstimee >= 10
            ? const Color(0xFFFFB74D)
            : const Color(0xFFEF5350);
""", """    // ★ NA-19 : probabilité implicite du marché pour CE type de pari, sur les
    //   chevaux qui seraient joués ; `null` si le champ ne le permet pas.
    final probaMarche = _probabiliteMarchePour(_typeFeuillePour(r.type));
    final double? probaPct =
        probaMarche.fraction == null ? null : probaMarche.fraction! * 100.0;
    final probColor = probaPct == null
        ? const Color(0xFF78909C)
        : probaPct >= 30
            ? _green
            : probaPct >= 10
                ? const Color(0xFFFFB74D)
                : const Color(0xFFEF5350);
""")
ok &= sub("""                    child: Text('~${r.probabiliteEstimee.toStringAsFixed(0)}% réussite',
""", """                    child: Text(probaMarche.libelle,
""")

# 6. libellés inexacts du calculateur
ok &= sub("""                'Gains estimatifs basés sur les cotes IA. Les gains réels dépendent du dividende PMU final.',
""", """                'Gains estimatifs calculés sur les cotes PMU lues avant le départ. Les gains réels dépendent du rapport PMU définitif.',
""")
ok &= sub("""              'Simple Gagnant/Placé : cotes RÉELLES PMU actualisées en direct.\\n'
              'Tiercé/Quarté/Quinté : fourchettes basées sur les statistiques PMU réelles. Le dividende exact est fixé par PMU après la course et récupéré automatiquement.',
""", """              'Simple Gagnant : cote PMU lue avant le départ (ce n\\'est pas le rapport définitif).\\n'
              'Simple Placé : cote estimée à partir de la cote Gagnant.\\n'
              'Tiercé/Quarté/Quinté : fourchettes indicatives (ordre de grandeur). Le dividende exact est fixé par PMU après la course et récupéré automatiquement.\\n'
              '$kMentionProbabilitesMarche',
""")

for o in ops:
    print(('OK ' if o[1] == o[2] else 'KO ') + f"{o[1]}/{o[2]}  {o[0]}")
if not ok:
    print('AUCUNE ÉCRITURE'); sys.exit(1)
assert 'probabiliteEstimee' not in s.replace('`probabiliteEstimee`', '')
assert '_coteToProbaPct' not in s
open(p, 'w', encoding='utf-8').write(s)
print('ÉCRIT', len(orig), '->', len(s))
