# PC-10 second temps — affichage : ROI officiel dans les onglets et l'export,
# effectifs renommés, récupération des rapports à la demande. Ancres comptées.
import sys
R = '/home/user/flutter_app/'
ops = []; F = {}
def sub(s, a, b, n=1, nom=''):
    c = s.count(a); ops.append((nom or a[:40].replace('\n', ' '), c, n))
    return s.replace(a, b) if c == n else s

IMP_OFF = "import 'roi_officiel_widgets.dart';\n"

# ── roi_tab_global.dart ─────────────────────────────────────────────────────
p = 'lib/widgets/roi/roi_tab_global.dart'
s = open(R + p, encoding='utf-8').read()
s = sub(s, "import '../../services/roi_value_service.dart';\n",
        "import '../../services/finance_simulateur_officiel.dart';\nimport '../../services/roi_value_service.dart';\n" + IMP_OFF, nom='g import')
s = sub(s, "    final parDisc  = RoiValueService.instance.roiParDiscipline(filters);\n",
        "    final parDisc  = RoiValueService.instance.roiParDiscipline(filters);\n"
        "    final officiel = RoiValueService.instance.bilanOfficiel(filters);\n"
        "    final officielParDisc = <String, BilanFinancierSimule>{\n"
        "      for (final o in\n"
        "          RoiValueService.instance.bilanOfficielParDiscipline(filters))\n"
        "        o.label: o.bilan,\n"
        "    };\n", nom='g calcul')
s = sub(s, "        _carteRoiGlobal(summary),\n        const SizedBox(height: 16),\n        _sectionTitle('📊 ROI par discipline'),\n        const SizedBox(height: 8),\n        ...parDisc.map((g) => _ligneDisc(g)),\n",
        "        CarteRoiOfficiel(bilan: officiel, cardColor: _card),\n        const SizedBox(height: 16),\n        _carteRoiGlobal(summary),\n        const SizedBox(height: 16),\n        _sectionTitle('📊 ROI par discipline'),\n        const SizedBox(height: 8),\n        ...parDisc.map((g) => _ligneDisc(g, officielParDisc[g.label])),\n", nom='g liste')
s = sub(s, "                child: Text('ROI estimé sur cote',", "                child: Text('ROI Simple Gagnant (dividende conservé)',", nom='g titre')
s = sub(s, "            _stat('Paris ROI', '${s.nbParisRoi}', Colors.white),\n            _stat('Gain net estimé',\n                libelleGainNetEstime(s),\n                gainColor),\n",
        "            _stat('Paris évalués', '${s.nbParisRoi}', Colors.white),\n            _stat('Paris chiffrés', '${s.nbParisChiffrables}', Colors.white),\n            _stat('Gain net (S. Gagnant)',\n                libelleGainNetEstime(s),\n                gainColor),\n            _stat('Mises chiffrées',\n                '${s.misesChiffrables.toStringAsFixed(2)} €', Colors.white70),\n", nom='g stats')
s = sub(s, "  Widget _ligneDisc(RoiByGroup g) {\n", "  Widget _ligneDisc(RoiByGroup g, BilanFinancierSimule? b) {\n", nom='g sig')
s = sub(s, "            Text(\n              libelleRoiEstime(s),\n              style: TextStyle(\n                  color: roiColor, fontSize: 18,\n                  fontWeight: FontWeight.bold),\n            ),\n          ]),\n",
        "            if (b != null)\n              Text(\n                libelleRoiOfficiel(b),\n                style: TextStyle(\n                    color: couleurRoiOfficiel(b), fontSize: 18,\n                    fontWeight: FontWeight.bold),\n              ),\n            if (b != null)\n              Text('officiel · ${libelleEffectifOfficiel(b)}',\n                  style: const TextStyle(color: Colors.white38, fontSize: 12)),\n            if (s.roiChiffrable)\n              Text('S. Gagnant ${libelleRoiEstime(s)}',\n                  style: TextStyle(color: roiColor, fontSize: 13)),\n          ]),\n", nom='g ligne')
s = sub(s, "      '💡 ROI calculé sur mise virtuelle de 1 € par pari.\\n'\n      'Seuls les pronostics avec cote PMU disponible sont inclus.\\n$kMentionRoiEstime',\n",
        "      '💡 $kMentionRoiOfficiel\\n\\n$kMentionRoiEstime\\n\\n'\n      '« Paris évalués » : paris conseillés dont le résultat est connu, gagnés '\n      'ou perdus ; le taux de réussite porte sur eux.',\n", nom='g note')
F[p] = s

# ── roi_tab_type_pari.dart ──────────────────────────────────────────────────
p = 'lib/widgets/roi/roi_tab_type_pari.dart'
s = open(R + p, encoding='utf-8').read()
s = sub(s, "import '../../services/roi_value_service.dart';\n",
        "import '../../services/finance_simulateur_officiel.dart';\nimport '../../services/roi_value_service.dart';\n" + IMP_OFF, nom='t import')
s = sub(s, "    final groupes = RoiValueService.instance.roiParTypePari(filters);\n    final avecDonnees = groupes.where((g) => g.summary.nbParisRoi > 0).toList();\n\n    if (avecDonnees.isEmpty) {\n      return const Center(",
        "    final groupes = RoiValueService.instance.roiParTypePari(filters);\n    final avecDonnees = groupes.where((g) => g.summary.nbParisRoi > 0).toList();\n    final officiels = <String, BilanFinancierSimule>{\n      for (final o\n          in RoiValueService.instance.bilanOfficielParTypePari(filters))\n        o.label: o.bilan,\n    };\n\n    if (avecDonnees.isEmpty) {\n      return const Center(", nom='t calcul')
s = sub(s, "        ...groupes.map((g) => _ligneType(g)),\n", "        ...groupes.map((g) => _ligneType(g, officiels[g.label]!)),\n", nom='t liste')
s = sub(s, "  Widget _ligneType(RoiByGroup g) {\n    final s        = g.summary;\n    final roiColor = s.nbParisRoi == 0\n        ? Colors.white24\n        : !s.roiChiffrable ? Colors.white38 : s.roi >= 0 ? Colors.greenAccent : Colors.redAccent;\n",
        "  Widget _ligneType(RoiByGroup g, BilanFinancierSimule b) {\n    final s        = g.summary;\n    final roiColor = s.nbParisRoi == 0\n        ? Colors.white24\n        : couleurRoiOfficiel(b);\n", nom='t sig')
s = sub(s, "                    : libelleRoiEstime(s),\n", "                    : libelleRoiOfficiel(b),\n", nom='t colonne')
s = sub(s, "                Text(\n                  'Gain net estimé : ${libelleGainNetEstime(s)}',\n                  style: TextStyle(\n                      color: !s.roiChiffrable ? Colors.white38 : s.gainNet >= 0 ? Colors.greenAccent : Colors.redAccent,\n                      fontSize: 14),\n                ),\n",
        "                Text(\n                  'Officiel : net ${libelleNetOfficiel(b)} · '\n                  '${libelleEffectifOfficiel(b)}',\n                  style: TextStyle(color: couleurRoiOfficiel(b), fontSize: 14),\n                ),\n                if (s.roiChiffrable)\n                  Text(\n                    'Dividende conservé : ROI ${libelleRoiEstime(s)} · '\n                    'net ${libelleGainNetEstime(s)}',\n                    style: TextStyle(\n                        color: s.gainNet >= 0\n                            ? Colors.greenAccent\n                            : Colors.redAccent,\n                        fontSize: 14),\n                  ),\n", nom='t ligne2')
s = sub(s, "      '💡 Mise virtuelle 1 € par pari. '\n      'Seuls les types avec cote PMU disponible sont inclus.\\n$kMentionRoiEstime',\n",
        "      '💡 Colonne ROI : aux rapports officiels. « Nb » et « Réussite » : '\n      'paris conseillés dont le résultat est connu, selon le critère de bon '\n      'conseil de l\\'IA.\\n\\n$kMentionRoiOfficiel\\n\\n$kMentionRoiEstime',\n", nom='t note')
F[p] = s

# ── roi_value_screen.dart ───────────────────────────────────────────────────
p = 'lib/screens/roi_value_screen.dart'
s = open(R + p, encoding='utf-8').read()
s = sub(s, "import '../services/roi_value_service.dart';\n",
        "import '../services/finance_simulateur_officiel.dart';\nimport '../services/roi_value_service.dart';\nimport '../widgets/roi/roi_officiel_widgets.dart';\n", nom='e import')
s = sub(s, "  static const _typesPari   = [\n    'Tous', 'Simple Gagnant', 'Simple Placé',\n    'Couplé Gagnant', 'Couplé Placé',\n    'Tiercé', 'Quarté+', 'Quinté+',\n  ];\n\n  bool _exporting = false;\n\n  @override\n  void initState() {\n    super.initState();\n    _tabController = TabController(length: 5, vsync: this);\n  }\n",
        "  static const _typesPari   = ['Tous', ...kTypesPariRoi];\n\n  bool _exporting = false;\n  bool _recuperation = false;\n\n  @override\n  void initState() {\n    super.initState();\n    _tabController = TabController(length: 5, vsync: this);\n    // ★ PC-10 : le ROI officiel lit le dépôt des résultats officiels.\n    RoiValueService.instance.chargerDepotOfficiel().then((_) {\n      if (mounted) setState(() {});\n    });\n  }\n\n  /// ★ PC-10 — récupération, À LA DEMANDE, des rapports officiels manquants.\n  Future<void> _recupererOfficiels() async {\n    if (_recuperation) return;\n    setState(() => _recuperation = true);\n    CompletementOfficiel? r;\n    try {\n      r = await RoiValueService.instance.completerRapportsOfficiels(_filters);\n    } catch (_) {\n      r = null;\n    }\n    if (!mounted) return;\n    setState(() => _recuperation = false);\n    ScaffoldMessenger.of(context).showSnackBar(SnackBar(\n      content: Text(r == null\n          ? 'Récupération des rapports officiels impossible.'\n          : '${r.obtenues} résultat(s) officiel(s) obtenu(s) sur '\n              '${r.tentees} course(s) interrogée(s)'\n              '${r.restantes > 0 ? ' — ${r.restantes} restante(s)' : ''}.'),\n    ));\n  }\n\n  Widget _buildBarreOfficielle() {\n    final n = RoiValueService.instance\n        .coursesSansRapportOfficiel(_filters)\n        .length;\n    if (n == 0) return const SizedBox.shrink();\n    return Container(\n      color: _card,\n      padding: const EdgeInsets.fromLTRB(12, 0, 4, 4),\n      child: Row(children: [\n        Expanded(\n          child: Text(\n            '$n course(s) sans rapport officiel conservé',\n            style: const TextStyle(color: Colors.white54, fontSize: 13),\n          ),\n        ),\n        TextButton(\n          onPressed: _recuperation ? null : _recupererOfficiels,\n          child: Text(_recuperation ? 'Récupération…' : 'Récupérer'),\n        ),\n      ]),\n    );\n  }\n", nom='e etat')
s = sub(s, "          _buildFiltres(),\n          Expanded(\n            child: TabBarView(", "          _buildFiltres(),\n          _buildBarreOfficielle(),\n          Expanded(\n            child: TabBarView(", nom='e barre')
s = sub(s, "    final parDisc = RoiValueService.instance.roiParDiscipline(filters);\n\n    if (summary.nbCourses == 0) {\n      return [_vide('Aucun pronostic avec résultat\\npour les filtres sélectionnés.')];\n    }\n\n    return [\n      _carteRoiGlobal(summary),\n      const SizedBox(height: 16),\n      _sectionTitle('📊 ROI par discipline'),\n      const SizedBox(height: 8),\n      ...parDisc.map((g) => _ligneDisc(g)),\n      const SizedBox(height: 24),\n      _noteBasPage('💡 ROI calculé sur mise virtuelle de 1 € par pari.\\n'\n          'Seuls les pronostics avec cote PMU disponible sont inclus.\\n$kMentionRoiEstime'),\n",
        "    final parDisc = RoiValueService.instance.roiParDiscipline(filters);\n    final officiel = RoiValueService.instance.bilanOfficiel(filters);\n    final officielParDisc = <String, BilanFinancierSimule>{\n      for (final o in\n          RoiValueService.instance.bilanOfficielParDiscipline(filters))\n        o.label: o.bilan,\n    };\n\n    if (summary.nbCourses == 0) {\n      return [_vide('Aucun pronostic avec résultat\\npour les filtres sélectionnés.')];\n    }\n\n    return [\n      CarteRoiOfficiel(bilan: officiel, cardColor: cardColor),\n      const SizedBox(height: 16),\n      _carteRoiGlobal(summary),\n      const SizedBox(height: 16),\n      _sectionTitle('📊 ROI par discipline'),\n      const SizedBox(height: 8),\n      ...parDisc.map((g) => _ligneDisc(g, officielParDisc[g.label])),\n      const SizedBox(height: 24),\n      _noteBasPage('💡 $kMentionRoiOfficiel\\n\\n$kMentionRoiEstime'),\n", nom='e global')
s = sub(s, "          const Text('ROI estimé sur cote',\n              style: TextStyle(color: Colors.white70, fontSize: 16)),\n",
        "          const Expanded(\n            child: Text('ROI Simple Gagnant (dividende conservé)',\n                style: TextStyle(color: Colors.white70, fontSize: 16)),\n          ),\n          const SizedBox(width: 8),\n", nom='e titre')
s = sub(s, "          _stat('Paris ROI',     '${s.nbParisRoi}',          Colors.white),\n          _stat('Gain net estimé',\n              libelleGainNetEstime(s),\n              gainColor),\n",
        "          _stat('Paris évalués', '${s.nbParisRoi}',          Colors.white),\n          _stat('Paris chiffrés', '${s.nbParisChiffrables}', Colors.white),\n          _stat('Gain net (S. Gagnant)',\n              libelleGainNetEstime(s),\n              gainColor),\n          _stat('Mises chiffrées',\n              '${s.misesChiffrables.toStringAsFixed(2)} €', Colors.white70),\n", nom='e stats')
s = sub(s, "  Widget _ligneDisc(RoiByGroup g) {\n", "  Widget _ligneDisc(RoiByGroup g, BilanFinancierSimule? b) {\n", nom='e sig disc')
s = sub(s, "            Text(\n              libelleRoiEstime(s),\n              style: TextStyle(color: roiColor, fontSize: 18,\n                  fontWeight: FontWeight.bold),\n            ),\n          ]),\n",
        "            if (b != null)\n              Text(\n                libelleRoiOfficiel(b),\n                style: TextStyle(color: couleurRoiOfficiel(b), fontSize: 18,\n                    fontWeight: FontWeight.bold),\n              ),\n            if (b != null)\n              Text('officiel · ${libelleEffectifOfficiel(b)}',\n                  style: const TextStyle(color: Colors.white38, fontSize: 12)),\n            if (s.roiChiffrable)\n              Text('S. Gagnant ${libelleRoiEstime(s)}',\n                  style: TextStyle(color: roiColor, fontSize: 13)),\n          ]),\n", nom='e ligne disc')
s = sub(s, "    final avecDonnees = groupes.where((g) => g.summary.nbParisRoi > 0).toList();\n    if (avecDonnees.isEmpty) {\n      return [_vide('Aucune donnée disponible.\\nEnregistrez des résultats pour voir le ROI par type.')];\n    }\n    return [\n      _headerTypePari(),\n      const SizedBox(height: 8),\n      ...groupes.map((g) => _ligneType(g)),\n      const SizedBox(height: 16),\n      _noteBasPage('💡 Mise virtuelle 1 € par pari. '\n          'Seuls les types avec cote PMU disponible sont inclus.\\n$kMentionRoiEstime'),\n",
        "    final avecDonnees = groupes.where((g) => g.summary.nbParisRoi > 0).toList();\n    final officiels = <String, BilanFinancierSimule>{\n      for (final o\n          in RoiValueService.instance.bilanOfficielParTypePari(filters))\n        o.label: o.bilan,\n    };\n    if (avecDonnees.isEmpty) {\n      return [_vide('Aucune donnée disponible.\\nEnregistrez des résultats pour voir le ROI par type.')];\n    }\n    return [\n      _headerTypePari(),\n      const SizedBox(height: 8),\n      ...groupes.map((g) => _ligneType(g, officiels[g.label]!)),\n      const SizedBox(height: 16),\n      _noteBasPage('💡 Colonne ROI : aux rapports officiels.\\n\\n'\n          '$kMentionRoiOfficiel\\n\\n$kMentionRoiEstime'),\n", nom='e type')
s = sub(s, "  Widget _ligneType(RoiByGroup g) {\n    final s        = g.summary;\n    final roiColor = s.nbParisRoi == 0 ? Colors.white24\n        : !s.roiChiffrable ? Colors.white38 : s.roi >= 0 ? Colors.greenAccent : Colors.redAccent;\n",
        "  Widget _ligneType(RoiByGroup g, BilanFinancierSimule b) {\n    final s        = g.summary;\n    final roiColor = s.nbParisRoi == 0 ? Colors.white24\n        : couleurRoiOfficiel(b);\n", nom='e sig type')
s = sub(s, "                  : libelleRoiEstime(s),\n", "                  : libelleRoiOfficiel(b),\n", nom='e colonne')
s = sub(s, "          Row(children: [\n            Text(\n              'Gain net estimé : ${libelleGainNetEstime(s)}',\n              style: TextStyle(\n                  color: !s.roiChiffrable ? Colors.white38 : s.gainNet >= 0 ? Colors.greenAccent : Colors.redAccent,\n                  fontSize: 14),\n            ),\n            const SizedBox(width: 16),\n            if (s.coteMoyenneGagnants > 0)\n              Text('Cote moy. : ${s.coteMoyenneGagnants.toStringAsFixed(2)}',\n                  style: const TextStyle(color: Colors.amber, fontSize: 14)),\n          ]),\n",
        "          Wrap(spacing: 16, runSpacing: 4, children: [\n            Text(\n              'Officiel : net ${libelleNetOfficiel(b)} · '\n              '${libelleEffectifOfficiel(b)}',\n              style: TextStyle(color: couleurRoiOfficiel(b), fontSize: 14),\n            ),\n            if (s.roiChiffrable)\n              Text(\n                'Dividende conservé : ROI ${libelleRoiEstime(s)} · '\n                'net ${libelleGainNetEstime(s)}',\n                style: TextStyle(\n                    color: s.gainNet >= 0\n                        ? Colors.greenAccent\n                        : Colors.redAccent,\n                    fontSize: 14),\n              ),\n            if (s.coteMoyenneGagnants > 0)\n              Text('Cote moy. : ${s.coteMoyenneGagnants.toStringAsFixed(2)}',\n                  style: const TextStyle(color: Colors.amber, fontSize: 14)),\n          ]),\n", nom='e ligne2')
F[p] = s

# ── simulation_screen.dart (libellé de l'effectif du Laboratoire) ───────────
p = 'lib/screens/simulation_screen.dart'
s = open(R + p, encoding='utf-8').read()
s = sub(s, "          'Courses ROI : ${res.apres.nbCoursesRoi} (dividende ou cote disponibles)',",
        "          'Courses ROI : ${res.apres.nbCoursesRoi} (1 € en Simple Gagnant sur le favori simulé ; '\n          'résultat officiel conservé, sinon dividende Gagnant relevé ; perdues comprises)',", nom='labo libelle')
F[p] = s

for o in ops: print(o)
if any(c != n for _, c, n in ops):
    print('AUCUNE ÉCRITURE'); sys.exit(1)
for p, s in F.items(): open(R + p, 'w', encoding='utf-8').write(s)
print('ÉCRIT', list(F))
