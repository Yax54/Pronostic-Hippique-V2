// ═══════════════════════════════════════════════════════════════════════════
//  BetBottomSheet — Fiche de pari universelle Pronostic Hippique v3.0
//
//  Nouvelles fonctionnalités :
//   • Liens directs vers PMU, Betclic, Winamax, Unibet, ZEbet, ParionsSport
//   • Calculateur de gains multi-type (Simple, Placé, Couplé, Tiercé, Quinté+)
//   • Comparateur de cotes entre bookmakers
//   • Mise choisie par le parieur (plus de mise présélectionnée par le score IA)
// ═══════════════════════════════════════════════════════════════════════════

import 'package:pronostic_hippique/widgets/adaptation/cadre_adaptatif.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';
import '../models/zt_models.dart';
import '../models/pmu_models.dart';
import '../providers/pmu_provider.dart';
import '../services/alert_service.dart';
import '../services/bookmaker_service.dart';
import '../services/gain_calculator.dart';
import '../services/gain_mise_calculator.dart'; // ★ SOUS-LOT B : mises et gains
import '../services/data_refresh_service.dart'; // ★ Lot 4 : fix écran gris
import '../services/ia_memory_service.dart';
import '../services/probabilite_pari_marche.dart'; // ★ NA-19
import '../utils/probabilites_marche.dart'; // ★ NA-19
import '../services/ia_pronostic_engine.dart';
// ★ §2/§3 — point d'entrée UNIQUE des consommateurs : il lit la décision
//   persistée à T0, et ne décide à l'instant que s'il n'y en a aucune.
import '../services/decision_persistee_course.dart' show deciderOuLire;
// ★ ÉTAPE 4-F (2/5) : référentiel canonique en LECTURE SEULE, uniquement pour
//   traduire un libellé de pari en code API PMU. Ce fichier n'a aucun import :
//   il est pur, et l'importer n'introduit aucun effet de bord.
import '../services/referentiel_paris_pmu.dart'
    show
        typePmuDepuisLibelleHistorique,
        codeApiPourTypePmu,
        exigeOrdreExactSaisie;
import '../utils/format_euros.dart';
// ★ BLOC 3 / LOT 2 — A48 : autorité centralisée de concordance de l'identité
//   mémoire IA (le producteur ne forge plus d'identité depuis la clé de
//   stockage du ticket).
import '../utils/date_utils.dart' show verifierCleMemoireIa;
import 'paris/mise_manuelle_dialog.dart';
import '../utils/type_pari_utils.dart'; // ★ B2-A : détection Gagnant+Placé
import 'type_pari_badge.dart'; // ★ v10.32
// ★ CHANTIER 56 / LOT 3 / É9 — les deux pronostics, format compact.
import 'ia/ligne_double_compacte.dart';

// ── Point d'entrée public ────────────────────────────────────────────────────

void showBetSheet(
  BuildContext context, {
  required ZtReunion reunion,
  required ZtCourse course,
  required AlertService alertService,
  required VoidCallback onBetPlaced,
  ZtPartant? chevalSuggere,
  String? overrideKey,
}) {
  // ★ FIX BUG ÉCRAN GRIS (Lot 4) :
  // showModalBottomSheet crée une nouvelle route isolée → les Providers
  // du contexte parent (PmuProvider, DataRefreshService) sont perdus.
  // Solution : capturer les providers AVANT d'ouvrir le sheet, puis les
  // réinjecter via MultiProvider.value dans le builder.
  // useSafeArea: true → Flutter gère le padding système Android/iOS
  // → évite l'écran gris sur certains appareils.
  final pmuProvider        = context.read<PmuProvider>();
  final dataRefreshService = context.read<DataRefreshService>();

  showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: Colors.transparent,
    builder: (sheetContext) {
      try {
        return MultiProvider(
          providers: [
            ChangeNotifierProvider<PmuProvider>.value(value: pmuProvider),
            ChangeNotifierProvider<DataRefreshService>.value(value: dataRefreshService),
          ],
          child: Padding(
            padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(sheetContext).bottom),
            child: _BetSheet(
            reunion: reunion,
            course: course,
            alertService: alertService,
            onBetPlaced: onBetPlaced,
            chevalSuggere: chevalSuggere,
            overrideKey: overrideKey,
          )),
        );
      } catch (e, stack) {
        // Filet de sécurité permanent : si le sheet plante un jour,
        // affiche l'erreur exacte au lieu d'un écran gris muet.
        return Container(
          height: 300,
          decoration: const BoxDecoration(
            color: Color(0xFF1A0000),
            borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
          ),
          padding: const EdgeInsets.all(20),
          child: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('🔴 ERREUR — merci de copier ce message',
                    style: TextStyle(color: Colors.red, fontSize: 14, fontWeight: FontWeight.bold)),
                const SizedBox(height: 12),
                Text('$e', style: const TextStyle(color: Colors.orange, fontSize: 12)),
                const SizedBox(height: 8),
                Text(stack.toString().split('\n').take(6).join('\n'),
                    style: const TextStyle(color: Colors.white38, fontSize: 11)),
              ],
            ),
          ),
        );
      }
    },
  );
}

// ── Widget principal ──────────────────────────────────────────────────────────

class _BetSheet extends StatefulWidget {
  final ZtReunion reunion;
  final ZtCourse course;
  final AlertService alertService;
  final VoidCallback onBetPlaced;
  final ZtPartant? chevalSuggere;
  final String? overrideKey;

  const _BetSheet({
    required this.reunion,
    required this.course,
    required this.alertService,
    required this.onBetPlaced,
    this.chevalSuggere,
    this.overrideKey,
  });

  @override
  State<_BetSheet> createState() => _BetSheetState();
}

class _BetSheetState extends State<_BetSheet> with SingleTickerProviderStateMixin {
  double _mise = 10.0;

  /// ★ B1-T12 / LOT 2-B — AFFICHAGE de la mise, sans arrondi trompeur.
  ///
  /// Avant ce lot, TOUT l'écran arrondissait la mise à l'euro via
  /// `toStringAsFixed(0)`. C'était acceptable tant que le Slider ne produisait
  /// que des ENTIERS ; la saisie
  /// libre permet désormais 10,50 € — l'afficher « 11 € » ou « 10 € »
  /// contredirait le montant réellement engagé.
  ///
  /// `fmtEuros` (déjà utilisé partout ailleurs dans le projet) donne
  /// « 10 » pour un entier et « 10.50 » pour une décimale : aucun « 10.0 »
  /// parasite. ⚠️ Seule la REPRÉSENTATION change : `_mise` reste le montant
  /// exact, et tous les calculs de gain continuent de l'utiliser tel quel.
  String get _miseAffichee => '${fmtEuros(_mise)} €';

  ZtPartant? _chevalSelectionne;
  TabController? _tabController;

  // Types de pari disponibles
  static const _typesPari = ['Simple Gagnant', 'Simple Placé', 'Gagnant+Placé', 'Couplé Gagnant', 'Couplé Placé', 'Tiercé', 'Quarté+', 'Quinté+'];
  int _typePariIndex = 0;

  /// ★ R13 — ORDRE DU PARI, réellement désigné par le parieur.
  ///
  /// Liste ordonnée des numéros dans l'ordre de son PRONOSTIC (1er, 2e, 3e…).
  /// C'est la seule source légitime de `numerosDansOrdre`.
  ///
  /// ⚠️ Ne jamais confondre avec trois notions voisines :
  ///   • l'**ordre de sélection** (`_numerosManuelsSel`, un `Set`) : effet de
  ///     bord de l'interface, sans intention ;
  ///   • `numerosJoues` : ensemble TRIÉ, comportement historique conservé ;
  ///   • l'**ordre d'arrivée officiel** : connu après la course, il ne se
  ///     saisit pas.
  ///
  /// Le parieur ne choisit JAMAIS « Ordre » ou « Désordre » : le guide PMU est
  /// explicite (« si vos chevaux arrivent dans l'ordre indiqué, vous gagnez le
  /// rapport Ordre ; s'ils arrivent dans un ordre différent, vous gagnez le
  /// rapport Désordre »). C'est l'arrivée qui qualifie le gain. On capture donc
  /// l'ordre prédit, et rien d'autre.
  final List<int> _ordrePronostic = [];

  // ── Sélection manuelle pour paris combinés ───────────────────────────────
  // Numéros sélectionnés manuellement par l'utilisateur (pour Tiercé/Quarté+/Quinté+)
  final Set<int> _numerosManuelsSel = {};
  bool _modeManuel = false; // false = auto IA, true = sélection manuelle

  // Couleurs
  static const _gold   = Color(0xFFFFD700);
  static const _green  = Color(0xFF4CAF7D);
  static const _dark   = Color(0xFF0A1628);
  static const _card   = Color(0xFF111F30);
  static const _dgreen = Color(0xFF2E7D52);

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 3, vsync: this);
    try {
      final partants = widget.course.partantsParRangIA;
      if (widget.chevalSuggere != null) {
        _chevalSelectionne = widget.chevalSuggere;
      } else if (partants.isNotEmpty) {
        _chevalSelectionne = partants.first;
      }
      // Adapter le type de pari selon la course
      if (widget.course.isQuinte && _typesPari.length > 7) {
        _typePariIndex = 7; // Quinté+
      }
      // ★ É10 renforcée — PLUS DE MISE PRÉSÉLECTIONNÉE PAR LE SCORE IA
      //   (décision de l'utilisateur). Avant : 20 € si score ≥ 80, 10 € si
      //   ≥ 65, 5 € si ≥ 50, sinon 2 €. Un score n'est pas une probabilité de
      //   gain et rien à l'écran n'annonçait ce barème. La mise de départ est
      //   désormais la valeur initiale du champ `_mise`, la même pour tous
      //   les chevaux ; le parieur la choisit ensuite lui-même (montants
      //   rapides ou saisie libre). Aucun nouveau barème n'est introduit, et
      //   la règle « une mise par composante » du Gagnant+Placé est intacte.
    } catch (e) {
      debugPrint('[BetSheet] initState erreur : $e');
      _typePariIndex = 0;
    }
  }

  @override
  void dispose() {
    _tabController?.dispose();
    super.dispose();
  }

  bool get _sansPartants => widget.course.partants.isEmpty;

  /// Vrai si aucun partant n'a de cote PMU disponible
  bool get _sansCote {
    if (widget.course.partants.isEmpty) return false;
    return widget.course.partants.every((p) => p.coteDecimale >= 99);
  }

  int get _nbPartants => widget.course.partants.length.clamp(5, 30);

  /// Vrai si le type de pari actuel est un combiné multi-chevaux
  bool get _estPariCombi {
    final t = _typesPari[_typePariIndex];
    return t == 'Couplé Gagnant' || t == 'Couplé Placé' ||
           t == 'Tiercé' || t == 'Quarté+' || t == 'Quinté+';
  }

  /// Vrai si c'est un Couplé (Gagnant ou Placé)
  bool get _estCouple {
    final t = _typesPari[_typePariIndex];
    return t == 'Couplé Gagnant' || t == 'Couplé Placé';
  }

  /// ★ ÉTAPE 4-F (2/5) — Code API PMU du pari actuellement sélectionné.
  ///
  /// Traduit le libellé affiché en code officiel via le RÉFÉRENTIEL canonique
  /// ([typePmuDepuisLibelleHistorique] puis [codeApiPourTypePmu]), plutôt que
  /// par une table recopiée à la main ici : si une correspondance évolue, elle
  /// évolue à un seul endroit.
  ///
  /// Rend `null` dans trois cas, et c'est VOLONTAIRE — on n'invente jamais :
  ///   • type non répertorié (libellé inconnu du référentiel) ;
  ///   • « Gagnant+Placé » : ce n'est PAS un pari PMU mais un ticket
  ///     applicatif à DEUX composantes (un Simple Gagnant + un Simple Placé).
  ///     Lui attribuer un code unique serait exactement l'assimilation
  ///     interdite ; le référentiel le laisse hors table pour cette raison ;
  ///   • type dont le référentiel ne publie pas de code.
  String? get _codePmuDuTypeChoisi {
    final type = typePmuDepuisLibelleHistorique(_typesPari[_typePariIndex]);
    if (type == null) return null;
    return codeApiPourTypePmu(type);
  }

  /// ★ R13 — Le type sélectionné impose-t-il de désigner les chevaux dans un
  /// ordre à la SAISIE ?
  ///
  /// Réponse du RÉFÉRENTIEL ([exigeOrdreExactSaisie]), pas d'une liste
  /// recopiée. Mesuré : `true` pour Tiercé, Quarté+ et Quinté+.
  ///
  /// ⚠️ Ne pas confondre avec `exigeOrdreExact` (calculateur de gains), qui
  ///    répond à une AUTRE question : « le paiement exige-t-il l'ordre exact ? »
  ///    et rend `false` pour ces trois types — puisqu'ils sont aussi payables
  ///    en Désordre ou en Bonus. Les deux fonctions ne divergent pas : elles
  ///    sont complémentaires. L'une parle de SAISIE, l'autre de PAIEMENT.
  bool get _ordonnancementRequis {
    final type = typePmuDepuisLibelleHistorique(_typesPari[_typePariIndex]);
    if (type == null) return false;
    return exigeOrdreExactSaisie(type) ?? false;
  }

  /// ★ R13 — Ordre réellement transmis au ticket.
  ///
  /// Rend la liste ordonnée des numéros joués UNIQUEMENT si :
  ///   • le type impose un ordre à la saisie, ET
  ///   • l'ordre saisi couvre exactement les numéros joués (mêmes chevaux).
  ///
  /// Sinon `null` : on n'invente jamais un ordre, et on ne présente jamais un
  /// tri arbitraire comme une prédiction du parieur.
  List<int>? get _numerosDansOrdreCapture {
    if (!_ordonnancementRequis) return null;
    final ordre = _ordrePronostic;
    if (ordre.isEmpty) return null;
    // Seuls comptent les numéros réellement joués (`_numerosFinaux` peut
    // tronquer si le parieur a sélectionné plus de chevaux que nécessaire).
    // On conserve l'ORDRE RELATIF choisi par le parieur pour ces chevaux.
    final attendus = _numerosFinaux;
    final ordreFiltre =
        ordre.where((n) => attendus.contains(n)).toList(growable: false);
    // L'ordre doit couvrir EXACTEMENT les mêmes chevaux que numerosJoues ;
    // sinon on ne peut pas affirmer connaître l'ordre du pari.
    if (ordreFiltre.length != attendus.length) return null;
    if (ordreFiltre.toSet().length != attendus.toSet().length) return null;
    return List<int>.unmodifiable(ordreFiltre);
  }

  /// ★ R13 — Variante transmise au ticket : TOUJOURS `null` en création.
  ///
  /// Le parieur ne choisit pas sa variante de rapport. Le guide PMU est
  /// explicite : c'est l'arrivée officielle qui décide si son ordre exact lui
  /// vaut le rapport Ordre, ou si ses chevaux dans un autre ordre lui valent le
  /// rapport Désordre. Écrire une variante ici serait inventer une décision
  /// que le parieur n'a jamais prise.
  ///
  /// Ce champ reste utile pour les libellés qui PORTENT la variante dans leur
  /// nom (`Tiercé Ordre`, `Couplé Ordre`), reconnus par `typePariDepuisLibelle`.
  String? get _varianteChoisiePourCapture => null;

  /// Nombre de chevaux requis selon le type de pari
  int get _nbChevauxRequis {
    switch (_typesPari[_typePariIndex]) {
      case 'Couplé Gagnant': return 2;
      case 'Couplé Placé':   return 2;
      case 'Tiercé':         return 3;
      case 'Quarté+':        return 4;
      case 'Quinté+':        return 5;
      default:               return 1;
    }
  }

  /// Liste des numéros finaux à jouer (manuel ou auto-IA)
  List<int> get _numerosFinaux {
    if (_modeManuel && _numerosManuelsSel.isNotEmpty) {
      final list = _numerosManuelsSel.toList()..sort();
      return list.take(_nbChevauxRequis).toList();
    }
    // Mode auto : cheval principal + meilleurs IA
    final partantsIA = widget.course.partantsParRangIA;
    final numerosAuto = <int>[];
    final numPrincipal = int.tryParse(_chevalSelectionne?.numero ?? '');
    if (numPrincipal != null) numerosAuto.add(numPrincipal);
    for (final p in partantsIA) {
      if (numerosAuto.length >= _nbChevauxRequis) break;
      final n = int.tryParse(p.numero);
      if (n != null && !numerosAuto.contains(n)) numerosAuto.add(n);
    }
    return numerosAuto;
  }

  /// Cote Gagnant brute du cheval sélectionné
  double get _coteGagnant {
    if (_chevalSelectionne == null) return 2.5;
    final c = _chevalSelectionne!.coteDecimale;
    return (c > 1 && c < 99) ? c : 2.5;
  }

  /// Cote Placé réelle PMU = (coteGagnant - 1) / diviseur + 1
  double get _cotePlacee =>
      GainCalculator.cotePlaceDepuisGagnant(_coteGagnant, _nbPartants);

  /// Cote affichée selon le TYPE de pari sélectionné
  double get _coteAffichee {
    final type = _typesPari[_typePariIndex];
    switch (type) {
      case 'Simple Placé':  return _cotePlacee;
      case 'Gagnant+Placé':  return _coteGagnant; // deux composantes, 2 mises
      case 'Couplé Placé':   return _cotePlacee;
      default:               return _coteGagnant;
    }
  }

  /// Gain estimé net selon le type de pari sélectionné
  double get _gainEstime {
    try {
    final type = _typesPari[_typePariIndex];
    switch (type) {
      case 'Simple Gagnant':
        return _mise * _coteGagnant - _mise;
      case 'Simple Placé':
        return _mise * _cotePlacee - _mise;
      case 'Gagnant+Placé':
        return _mise * _coteGagnant + _mise * _cotePlacee - _mise * 2;
      case 'Couplé Gagnant':
        // Estimation : cote1 × cote2 / facteur PMU ≈ 0.7
        return _mise * _getCoupleGagnantEstime() - _mise;
      case 'Couplé Placé':
        // Estimation : cotes placées réduites
        return _mise * _getCouplePlaceEstime() - _mise;
      case 'Tiercé':
        final cotes = _getCotes3();
        return GainCalculator.tierce(_mise, cotes, _nbPartants).gainNet;
      case 'Quarté+':
        final cotes = _getCotes4();
        return GainCalculator.quarte(_mise, cotes, _nbPartants).gainNet;
      case 'Quinté+':
        final cotes = _getCotes5();
        return GainCalculator.quinte(_mise, cotes, _nbPartants).gainNet;
      default:
        return _mise * _coteGagnant - _mise;
    }
    } catch (e) {
      debugPrint('[BetSheet] _gainEstime erreur : \$e');
      return 0.0;
    }
  }

  /// Retour total du billet si gagnant (ce que le billet rapporte, mise incluse)
  /// À utiliser pour l'AFFICHAGE sur le billet — différent de _gainEstime (gain net)
  ///
  /// ★ SOUS-LOT B : pour un « Gagnant+Placé », le billet porte DEUX composantes
  ///   (Gagnant + Placé). Le retour brut est la somme des deux retours, et la
  ///   mise totale est la somme des deux mises (20 € pour 10 €/composante).
  ///   L'ancienne formule `_gainEstime + _mise` n'ajoutait qu'UNE mise et
  ///   sous-estimait donc le retour de 10 € sur un ticket à 20 € engagés.
  double get _retourTotal {
    final type = _typesPari[_typePariIndex];
    if (type == 'Gagnant+Placé') {
      final res = calculerGain(composantes: [
        ComposanteMise(mise: _mise, rapport: _coteGagnant > 1 ? _coteGagnant : null),
        ComposanteMise(mise: _mise, rapport: _cotePlacee > 1 ? _cotePlacee : null),
      ]);
      // Si une cote manque, aucun retour n'est affichable : on ne fabrique
      // pas de montant (pas de ×2 de repli).
      return res.retourBrut ?? 0.0;
    }
    return _gainEstime + _mise;
  }

  /// Estimation cote Couplé Gagnant (2 chevaux dans le top 2, ordre indéfini)
  double _getCoupleGagnantEstime() {
    final cotes = _getCotes2();
    if (cotes.length < 2) return _coteGagnant * 1.5;
    // Formule approximative PMU : (c1 * c2) * 0.65 (marge PMU ~35%)
    return (cotes[0] * cotes[1] * 0.65).clamp(1.5, 999.0);
  }

  /// Estimation cote Couplé Placé (2 chevaux dans le top 3)
  double _getCouplePlaceEstime() {
    final cotes = _getCotes2();
    if (cotes.length < 2) return _cotePlacee * 1.3;
    final cp1 = GainCalculator.cotePlaceDepuisGagnant(cotes[0], _nbPartants);
    final cp2 = GainCalculator.cotePlaceDepuisGagnant(cotes[1], _nbPartants);
    return (cp1 * cp2 * 0.7).clamp(1.2, 99.0);
  }

  /// 2 cotes des chevaux sélectionnés (ou top-2 IA)
  List<double> _getCotes2() {
    final nums = _numerosFinaux.take(2).toList();
    final partants = widget.course.partants;
    final result = <double>[];
    for (final num in nums) {
      final p = partants.where((x) => int.tryParse(x.numero) == num).firstOrNull;
      if (p != null) {
        final c = p.coteDecimale;
        result.add((c > 1 && c < 90) ? c : 5.0);
      } else {
        result.add(5.0);
      }
    }
    while (result.length < 2) {
      result.add(5.0);
    }
    return result;
  }

  /// Mise réellement engagée (×2 pour Gagnant+Placé)
  double get _miseReelle {
    if (_typesPari[_typePariIndex] == 'Gagnant+Placé') return _mise * 2;
    return _mise;
  }

  List<double> _getCotes3() {
    final p = widget.course.partantsParRangIA;
    return p.take(3).map((x) {
      final c = x.coteDecimale; return (c > 1 && c < 90) ? c : 5.0;
    }).toList()..addAll(List.filled((3 - p.length).clamp(0, 3), 6.0));
  }

  List<double> _getCotes4() {
    final p = widget.course.partantsParRangIA;
    return p.take(4).map((x) {
      final c = x.coteDecimale; return (c > 1 && c < 90) ? c : 6.0;
    }).toList()..addAll(List.filled((4 - p.length).clamp(0, 4), 7.0));
  }

  List<double> _getCotes5() {
    final p = widget.course.partantsParRangIA;
    return p.take(5).map((x) {
      final c = x.coteDecimale; return (c > 1 && c < 90) ? c : 7.0;
    }).toList()..addAll(List.filled((5 - p.length).clamp(0, 5), 8.0));
  }

  bool get _peutValider {
    if (_sansPartants) return true;
    // Pour un Couplé : il faut exactement 2 numéros sélectionnés
    if (_estCouple) {
      return _numerosFinaux.length >= 2;
    }
    // Pour Tiercé/Quarté/Quinté en mode manuel : vérifier nb requis
    if (_estPariCombi && _modeManuel) {
      return _numerosManuelsSel.length >= _nbChevauxRequis;
    }
    return _chevalSelectionne != null;
  }

  // ── Recommandation IA du type de pari ───────────────────────────────────────
  //
  // ★ CORRECTION BLOC 1 — BL3-A26 (site n° 7, LE SEUL QUI ÉCRIT UNE VALEUR
  //   D'APPRENTISSAGE) et BL1-A02 / A08 / A14.
  //
  //   DÉFAUT MESURÉ : cette cascade était la 7ᵉ implémentation de « quel pari
  //   conseiller », avec des littéraux INTERNES (80 / 75 / 65 / 50 / 35 / 15)
  //   qui n'accédaient JAMAIS aux seuils appris. Or c'est elle qui alimente
  //   `typePariConseille` transmis à `IaMemoryService.enregistrerPronostic()`
  //   (plus bas dans ce fichier) : la boucle d'apprentissage des seuils
  //   recevait donc, sur le chemin utilisateur, une valeur produite par un
  //   barème qui n'utilise pas ces seuils. C'était le cœur de BL3-A26.
  //
  //   APRÈS : la DÉCISION vient de `cascadeRecommandation()` — la même source
  //   que Conseils, Best Bet, Widget, Alertes, l'isolate de rafraîchissement et
  //   la recréation de pronostics. Ce qui reste LOCAL est uniquement la
  //   PRÉSENTATION (indice d'onglet, emoji, libellé de risque, phrase
  //   explicative, probabilité et gain affichés) : ce sont des éléments d'UI
  //   qui n'ont aucune valeur d'apprentissage.
  //
  //   Aucune valeur numérique de seuil n'a été changée. Les libellés produits
  //   sont identiques (comparés par égalité de chaîne par la persistance).
  Map<String, dynamic> get _conseilIA {
    try {
      final sorted = widget.course.partantsParRangIA;
      if (sorted.isEmpty) {
        return _conseilIndisponible('Aucun partant classé par l\'IA.');
      }

      final reco = deciderOuLire(course: widget.course).recommandation;

      final String label = reco.typePari;
      final int index = _typesPari.indexOf(label);

      // Libellé de cascade qui n'a pas d'onglet jouable dans cette feuille
      // (abstention) : on n'invente pas de pari, on le dit.
      if (index < 0) {
        return _conseilIndisponible(reco.conseil);
      }

      final score  = sorted.first.scoreIA;
      final double? gainNet;
      if (!reco.coteDisponible) {
        // ★ BL1-A11 : sans cote, AUCUN gain chiffré — ni estimé, ni simulé.
        gainNet = null;
      } else {
        gainNet = _gainEstimePour(label);
      }

      return <String, dynamic>{
        'index': index,
        'emoji': _emojiPourType(label),
        'label': label,
        'risque': _risquePourType(label),
        'risqueColor': _couleurRisquePourType(label),
        'raison': reco.conseil,
        // ★ NA-19 : probabilité IMPLICITE DU MARCHÉ (en %), `null` si le
        //   champ ne permet pas de la calculer. Ce n'est pas une probabilité
        //   de l'IA : aucun score n'entre dans ce calcul.
        'probabilite': _probabiliteMarchePour(label).fraction == null
            ? null
            : _probabiliteMarchePour(label).fraction! * 100.0,
        'probabiliteLibelle': _probabiliteMarchePour(label).libelle,
        'gainEstime': gainNet,
        // ★ Champs de traçabilité : la feuille peut distinguer explicitement
        //   « montant inconnu » d'un montant nul.
        'coteDisponible': reco.coteDisponible,
        'scoreTop': score,
      };
    } catch (e) {
      debugPrint('[BetSheet] _conseilIA erreur : $e');
      return _conseilIndisponible('Données insuffisantes.');
    }
  }

  /// Abstention / indisponibilité : aucun pari n'est inventé.
  ///
  /// `index: -1` est volontaire : l'appelant ne doit PAS présélectionner un
  /// onglet de pari que la cascade n'a pas recommandé. Les montants sont
  /// explicitement `null` (inconnus), jamais `0` ni un chiffre de repli.
  Map<String, dynamic> _conseilIndisponible(String raison) => <String, dynamic>{
        'index': -1,
        'emoji': '⏸️',
        'label': 'À surveiller',
        'risque': 'Aucune recommandation',
        'risqueColor': const Color(0xFF78909C),
        'raison': raison,
        'probabilite': null,
        'probabiliteLibelle': libelleProbabiliteMarche(null),
        'gainEstime': null,
        'coteDisponible': false,
        'scoreTop': 0.0,
      };

  String _emojiPourType(String t) {
    switch (t) {
      case 'Simple Gagnant':  return '🏆';
      case 'Simple Placé':    return '🎯';
      case 'Gagnant+Placé':   return '🎯🏆';
      case 'Couplé Gagnant':  return '💑';
      case 'Couplé Placé':    return '💑🎯';
      case 'Tiercé':          return '📋';
      case 'Quarté+':         return '🟦';
      case 'Quinté+':         return '🌟';
      default:                return '📊';
    }
  }

  String _risquePourType(String t) {
    switch (t) {
      case 'Simple Gagnant':  return 'Risque modéré';
      case 'Simple Placé':    return 'Risque faible';
      case 'Gagnant+Placé':   return 'Risque couvert';
      case 'Couplé Gagnant':  return 'Risque modéré';
      case 'Couplé Placé':    return 'Risque faible';
      case 'Tiercé':          return 'Risque élevé';
      case 'Quarté+':         return 'Risque très élevé';
      case 'Quinté+':         return 'Risque élevé / Gros gains';
      default:                return 'Indéterminé';
    }
  }

  Color _couleurRisquePourType(String t) {
    switch (t) {
      case 'Simple Placé':
      case 'Couplé Placé':
      case 'Gagnant+Placé':
        return const Color(0xFF4CAF7D);
      case 'Simple Gagnant':
      case 'Couplé Gagnant':
      case 'Tiercé':
        return const Color(0xFFFFB74D);
      case 'Quarté+':
      case 'Quinté+':
        return const Color(0xFFEF5350);
      default:
        return const Color(0xFF78909C);
    }
  }

  /// Gain net affiché pour un type DONNÉ, quand la cote est disponible.
  ///
  /// ⚠️ Simple Gagnant / Simple Placé / Gagnant+Placé utilisent la COTE RÉELLE.
  ///    Couplé / Tiercé / Quarté+ / Quinté+ n'ont pas de rapport connu AVANT la
  ///    course et ne doivent pas être calculés par `mise × cote` (BL1-A11).
  ///    Pour eux aucun montant n'est rendu ici ; seule la probabilité implicite
  ///    du marché est affichée (voir `_probabiliteMarchePour`, NA-19).
  double? _gainEstimePour(String type) {
    switch (type) {
      case 'Simple Gagnant':
        return _mise * _coteGagnant - _mise;
      case 'Simple Placé':
        return _mise * _cotePlacee - _mise;
      case 'Gagnant+Placé':
        return _mise * _coteGagnant + _mise * _cotePlacee - _mise * 2;
      case 'Couplé Gagnant':
        return _mise * _getCoupleGagnantEstime() - _mise;
      case 'Couplé Placé':
        return _mise * _getCouplePlaceEstime() - _mise;
      // ★ BL1-A11 — PAS de `mise × cote` pour les paris combinés officiels :
      //   leur rapport est un DIVIDENDE publié après la course, jamais une cote
      //   de marché. On ne rend donc AUCUN montant.
      case 'Tiercé':
      case 'Quarté+':
      case 'Quinté+':
        return null;
      default:
        return null;
    }
  }

  /// ★ É10 renforcée / NA-19 (PC-08) — chevaux sur lesquels porterait un pari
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

  int get _numReunion {
    final m = RegExp(r'R(\d+)').firstMatch(widget.reunion.code);
    return int.tryParse(m?.group(1) ?? '1') ?? 1;
  }

  String get _courseKey {
    if (widget.overrideKey != null) return widget.overrideKey!;
    // ★ Fix écran gris : inclure la date pour éviter les collisions entre journées
    // Format identique à buildCourseKey() : R3C5_23042026 (ddmmyyyy)
    //
    // ★ BLOC 3 / LOT 2 — MANDAT CORRECTIF (§3) : LE JOUR VIENT DU PROGRAMME.
    //   DÉFAUT MESURÉ AVANT CORRECTION : la clé dérivait le jour de
    //   `course.heureDateTime`, c'est-à-dire de l'INSTANT de départ. Pour une
    //   course du programme du 27/12 partant le 28/12 à 00h15, la clé devenait
    //   `R1C3_28122026` — le LENDEMAIN — et ne retrouvait ni le programme
    //   (`dateStr = '27122026'`), ni l'arrivée officielle rangée sous
    //   `R1C3_27122026`, ni le pronostic IA. Le ticket était donc créé sous
    //   une identité que RIEN d'autre ne portait.
    //   APRÈS : `jourProgrammeJjmmaaaa` (issu de `dateStr`) est prioritaire ;
    //   l'instant de départ ne sert que de repli quand le jour du programme
    //   n'est pas établi — comportement historique, aucune régression.
    final jourProgramme = widget.course.jourProgrammeJjmmaaaa;
    if (jourProgramme != null) {
      return 'R${_numReunion}C${widget.course.numCourse}_$jourProgramme';
    }
    final d = widget.course.heureDateTime;
    final dateStr = '${d.day.toString().padLeft(2,'0')}${d.month.toString().padLeft(2,'0')}${d.year}';
    return 'R${_numReunion}C${widget.course.numCourse}_$dateStr';
  }

  Color _scoreColor(double score) {
    if (score >= 80) return _gold;
    if (score >= 65) return const Color(0xFF00C853);
    if (score >= 50) return _green;
    if (score >= 35) return const Color(0xFF9C27B0);
    return const Color(0xFFEF5350);
  }

  @override
  Widget build(BuildContext context) {
    // ★ Fix doublon : utiliser estDejaEnSuivi (cherche par préfixe baseKey)
    // isSuivi(key) cherche la clé exacte mais les storageKeys ont un timestamp
    final dejasuivi = widget.alertService.estDejaEnSuivi(_courseKey);

    return DraggableScrollableSheet(
      initialChildSize: 0.96,
      minChildSize: 0.5,
      maxChildSize: 1.0,
      expand: false,
      builder: (ctx, sheetScrollCtrl) {
        try {
          // Padding bas = nav bar Android (système)
          final bottomPad = MediaQuery.of(ctx).padding.bottom;
          return Container(
            decoration: const BoxDecoration(
              color: _dark,
              borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
            ),
            child: CorpsAdaptatif(
              children: [
                Container(
                  margin: const EdgeInsets.only(top: 10, bottom: 6),
                  width: 44, height: 4,
                  decoration: BoxDecoration(
                    color: Colors.white24,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
                _buildHeader(),
                if (dejasuivi) _buildDejasuiviBanner(ctx),
                _buildTabBar(),
                Expanded(
                  child: TabBarView(
                    controller: _tabController!,
                    children: [
                      _buildTabPari(sheetScrollCtrl, bottomPad),
                      _buildTabBookmakers(sheetScrollCtrl, bottomPad),
                      _buildTabCalculateur(sheetScrollCtrl, bottomPad),
                    ],
                  ),
                ),
              ],
            ),
          );
        } catch (e, stack) {
          // ★ Fix écran gris silencieux : si le build crash en release,
          // affiche un message d'erreur visible au lieu d'un fond transparent.
          debugPrint('[BetSheet] build crash: $e\n$stack');
          return Container(
            decoration: const BoxDecoration(
              color: Color(0xFF1A0A00),
              borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
            ),
            padding: const EdgeInsets.all(24),
            child: SingleChildScrollView(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    margin: const EdgeInsets.only(top: 8, bottom: 16),
                    width: 44, height: 4,
                    decoration: BoxDecoration(
                      color: Colors.white24,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                  const Text('🔴 Erreur d\'affichage',
                      style: TextStyle(color: Colors.red, fontSize: 16,
                          fontWeight: FontWeight.bold)),
                  const SizedBox(height: 8),
                  Text(
                    'Course : ${widget.course.nom} (R${_numReunion}C${widget.course.numCourse})',
                    style: const TextStyle(color: Colors.white70, fontSize: 13),
                  ),
                  const SizedBox(height: 12),
                  Text(e.toString(),
                      style: const TextStyle(color: Colors.orange, fontSize: 12)),
                  const SizedBox(height: 8),
                  Text(
                    stack.toString().split('\n').take(6).join('\n'),
                    style: const TextStyle(color: Colors.white30, fontSize: 10),
                  ),
                ],
              ),
            ),
          );
        }
      },
    );
  }

  // ── TabBar ──────────────────────────────────────────────────────────────────

  Widget _buildTabBar() {
    return Container(
      color: _card,
      child: TabBar(
        controller: _tabController!,
        isScrollable: MediaQuery.textScalerOf(context).scale(14) > 15 || MediaQuery.sizeOf(context).width < 300,
        tabAlignment: MediaQuery.textScalerOf(context).scale(14) > 15 || MediaQuery.sizeOf(context).width < 300 ? TabAlignment.start : TabAlignment.fill,
        labelPadding: const EdgeInsets.symmetric(horizontal: 5),
        indicatorColor: _green,
        indicatorWeight: 2.5,
        labelColor: _green,
        unselectedLabelColor: Colors.white38,
        labelStyle: const TextStyle(fontSize: 14, fontWeight: FontWeight.bold),
        tabs: const [
          Tab(text: '💰 Parier', icon: null),
          Tab(text: '🏦 Sites', icon: null),
          Tab(text: '📊 Calculateur', icon: null),
        ],
      ),
    );
  }

  // ── Onglet 1 : Pari ─────────────────────────────────────────────────────────

  Widget _buildTabPari(ScrollController sheetCtrl, double bottomPad) {
    final extraBottom = 40.0 + bottomPad;

    // Aucune cote PMU disponible — course étrangère ou cotes pas encore publiées
    if (_sansCote && !_sansPartants) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text('⚠️', style: TextStyle(fontSize: 48)),
              const SizedBox(height: 16),
              const Text(
                'Cotes PMU non disponibles',
                style: TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.bold),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 8),
              // Toutes les courses affichées sont françaises (filtre zone_turf_service).
              // Si les cotes manquent, c'est uniquement parce qu'elles ne sont pas
              // encore publiées par PMU (généralement 1h avant le départ).
              Column(children: [
                Text(
                  'Les cotes ne sont pas encore publiées par PMU pour cette course.\nRevenez environ 1h avant le départ.',
                  style: TextStyle(color: Colors.white.withValues(alpha: 0.6), fontSize: 14, height: 1.5),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 24),
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: const Color(0xFFFFB74D).withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: const Color(0xFFFFB74D).withValues(alpha: 0.4)),
                  ),
                  child: const Text(
                    '💡 Les cotes PMU sont généralement disponibles 1h avant le départ de la course.',
                    style: TextStyle(color: Color(0xFFFFB74D), fontSize: 13),
                    textAlign: TextAlign.center,
                  ),
                ),
              ]),
            ],
          ),
        ),
      );
    }

    return ListView(
      controller: sheetCtrl,
      padding: EdgeInsets.fromLTRB(18, 14, 18, extraBottom),
      physics: const AlwaysScrollableScrollPhysics(),
      children: [
        // ★ CHANTIER 56 / LOT 3 / É9 — LES DEUX PRONOSTICS (information).
        //
        //   Ce panneau est l'endroit où l'utilisateur ENGAGE de l'argent : il
        //   doit voir les deux pronostics conservés, avec leurs auras et le
        //   verrou T−10, au moment exact où il choisit.
        //
        //   ── CE QUI N'EST PAS TOUCHÉ, ET POURQUOI ──────────────────────────
        //
        //   ⚠️ Le sélecteur de cheval ci-dessous (`_buildChevalSelector`) et
        //      l'enregistrement d'apprentissage (`enregistrerPronostic`)
        //      RESTENT adossés à `partantsParRangIA` — la ligne 1, l'IA
        //      initiale. C'est la SEULE source d'apprentissage historique
        //      (§ consigne permanente) : la ligne 2 ne doit jamais y entrer.
        //      Raccorder ce panneau ne change donc AUCUNE règle métier : il
        //      ajoute un affichage informatif, il ne remplace pas la sélection.
        //
        //   La profondeur comparative de cinq rangs est indépendante
        //   du nombre de chevaux du pari réellement sélectionné.
        Container(
          margin: const EdgeInsets.only(bottom: 14),
          padding: const EdgeInsets.all(8),
          decoration: BoxDecoration(
            color: const Color(0xFF7C4DFF).withValues(alpha: 0.08),
            borderRadius: BorderRadius.circular(8),
            border: Border.all(
              color: const Color(0xFF7C4DFF).withValues(alpha: 0.25),
            ),
          ),
          child: LigneDoubleCompacte(
            course: widget.course,
            reunion: widget.reunion,
            nombreAffiche: 5,
            taillePastille: 24,
            afficherNoms: false,
          ),
        ),
        _buildChevalSelector(),
        const SizedBox(height: 14),
        _buildMiseSelector(),
        const SizedBox(height: 14),
        // ── Tableau comparatif TOUS les types de paris ──
        _buildTableauComparatifParis(),
        const SizedBox(height: 14),
        _buildConseilIA(),
        const SizedBox(height: 14),
        _buildTypePariSelector(),
        const SizedBox(height: 14),
        // Sélection manuelle uniquement pour paris combinés
        if (_estPariCombi) ...[
          _buildSelectionManuelleHeader(),
          const SizedBox(height: 10),
          if (_modeManuel) _buildGrilleNumeros(),
          const SizedBox(height: 14),
        ],
        _buildGainPreview(),
        const SizedBox(height: 20),
        _buildValiderBtn(context),
        const SizedBox(height: 14),
        _buildAccesRapideBookmakers(),
        const SizedBox(height: 20),
      ],
    );
  }

  // ── Tableau comparatif de tous les types de paris ────────────────────────────
  Widget _buildTableauComparatifParis() {
    final coteG  = _coteGagnant;
    final coteP  = _cotePlacee;
    final nb     = _nbPartants;
    final cotes3 = _getCotes3();
    final cotes4 = _getCotes4();
    final cotes5 = _getCotes5();
    final m      = _mise;

    // Construction des lignes : [emoji, nom, mise réelle, scénarios]
    // Chaque entrée : {emoji, nom, miseR, scenarios: [{label, gain, color}]}
    final rows = <Map<String, dynamic>>[
      {
        'emoji': '🏆', 'nom': 'Simple Gagnant', 'miseR': m,
        'coteLabel': '×${coteG.toStringAsFixed(2)}',
        'scenarios': [
          {'label': '1er ✅', 'gain': m * coteG - m, 'color': const Color(0xFF4CAF7D)},
          {'label': '2e+ ❌', 'gain': -m, 'color': const Color(0xFFEF5350)},
        ],
      },
      {
        'emoji': '🎯', 'nom': 'Simple Placé', 'miseR': m,
        'coteLabel': '×${coteP.toStringAsFixed(2)}',
        'scenarios': [
          {'label': 'Top3 ✅', 'gain': m * coteP - m, 'color': const Color(0xFF4CAF7D)},
          {'label': '4e+ ❌', 'gain': -m, 'color': const Color(0xFFEF5350)},
        ],
      },
      {
        'emoji': '🎯🏆', 'nom': 'Gagnant+Placé', 'miseR': m * 2,
        'coteLabel': '×2 mise',
        'scenarios': [
          {'label': '1er ✅✅', 'gain': m * coteG + m * coteP - m * 2, 'color': const Color(0xFF4CAF7D)},
          {'label': '2e/3e 🥈', 'gain': m * coteP - m * 2, 'color': const Color(0xFFFFB74D)},
          {'label': '4e+ ❌', 'gain': -m * 2, 'color': const Color(0xFFEF5350)},
        ],
      },
      {
        'emoji': '🔗', 'nom': 'Couplé Gagnant', 'miseR': m,
        'coteLabel': '≈×${(() { final cg = GainCalculator.couple(m, cotes3.isNotEmpty ? cotes3[0] : coteG, cotes3.length >= 2 ? cotes3[1] : coteG * 0.6); return ((cg.gainNet + m) / m).toStringAsFixed(1); })()}',
        'scenarios': () {
          final r = GainCalculator.couple(m, cotes3.isNotEmpty ? cotes3[0] : coteG, cotes3.length >= 2 ? cotes3[1] : coteG * 0.6);
          return [
            {'label': 'Top2 ✅', 'gain': r.gainNet, 'color': const Color(0xFF4CAF7D)},
            {'label': 'Raté ❌', 'gain': -m, 'color': const Color(0xFFEF5350)},
          ];
        }(),
      },
      {
        'emoji': '🔗🎯', 'nom': 'Couplé Placé', 'miseR': m,
        'coteLabel': '2 ds top3',
        'scenarios': [
          {'label': 'Top3 ✅', 'gain': m * _getCouplePlaceEstime() - m, 'color': const Color(0xFF4CAF7D)},
          {'label': 'Raté ❌', 'gain': -m, 'color': const Color(0xFFEF5350)},
        ],
      },
      {
        'emoji': '📋', 'nom': 'Tiercé', 'miseR': m,
        'coteLabel': '3 dans top3',
        'scenarios': () {
          final r = GainCalculator.tierce(m, cotes3, nb);
          return [
            {'label': 'En ordre ✅', 'gain': r.gainNet, 'color': const Color(0xFF4CAF7D)},
            {'label': 'Désordre 🥈', 'gain': r.gainSiDesordre ?? 0, 'color': const Color(0xFFFFB74D)},
            {'label': 'Raté ❌', 'gain': -m, 'color': const Color(0xFFEF5350)},
          ];
        }(),
      },
      {
        'emoji': '🎰', 'nom': 'Quarté+', 'miseR': m,
        'coteLabel': '4 dans top4',
        'scenarios': () {
          final r = GainCalculator.quarte(m, cotes4, nb);
          return [
            {'label': 'En ordre ✅', 'gain': r.gainNet, 'color': const Color(0xFF4CAF7D)},
            {'label': 'Désordre 🥈', 'gain': r.gainSiDesordre ?? 0, 'color': const Color(0xFFFFB74D)},
            {'label': 'Raté ❌', 'gain': -m, 'color': const Color(0xFFEF5350)},
          ];
        }(),
      },
      {
        'emoji': '🌟', 'nom': 'Quinté+', 'miseR': m,
        'coteLabel': '5 dans top5',
        'scenarios': () {
          final r = GainCalculator.quinte(m, cotes5, nb);
          return [
            {'label': 'En ordre ✅', 'gain': r.gainNet, 'color': const Color(0xFF4CAF7D)},
            {'label': 'Désordre 🥈', 'gain': r.gainSiDesordre ?? 0, 'color': const Color(0xFFFFB74D)},
            {'label': 'Bonus 4/5 ⭐', 'gain': r.gainBonus4sur5 ?? 0, 'color': const Color(0xFF64B5F6)},
            {'label': 'Raté ❌', 'gain': -m, 'color': const Color(0xFFEF5350)},
          ];
        }(),
      },
    ];

    // Conseil IA actuel — pour mettre en avant le type recommandé
    final conseilLabel = (_conseilIA['label'] as String? ?? '').toLowerCase();
    String typeRecommande() {
      if (conseilLabel.contains('quinté')) return 'Quinté+';
      if (conseilLabel.contains('quarté')) return 'Quarté+';
      if (conseilLabel.contains('tiercé')) return 'Tiercé';
      if (conseilLabel.contains('couplé gagnant')) return 'Couplé Gagnant';
      if (conseilLabel.contains('couplé placé')) return 'Couplé Placé';
      if (conseilLabel.contains('placé')) return 'Simple Placé';
      if (conseilLabel.contains('gagnant+placé') || conseilLabel.contains('gagnant + placé')) return 'Gagnant+Placé';
      return 'Simple Gagnant';
    }
    final typeRecom = typeRecommande();

    return Container(
      decoration: BoxDecoration(
        color: const Color(0xFF0D1520),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: Colors.white.withValues(alpha: 0.08)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // En-tête
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            decoration: BoxDecoration(
              color: const Color(0xFF1A2F3D),
              borderRadius: const BorderRadius.vertical(top: Radius.circular(14)),
            ),
            child: LigneFluide(children: [
              const Text('📊', style: TextStyle(fontSize: 16)),
              const SizedBox(width: 8),
              const Text('Tous les types de paris',
                  style: TextStyle(color: Colors.white, fontSize: 14, fontWeight: FontWeight.bold)),
              const Spacer(),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: const Color(0xFFFFD700).withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text('Mise : ${m.toStringAsFixed(0)}€',
                    style: const TextStyle(color: Color(0xFFFFD700), fontSize: 12, fontWeight: FontWeight.bold)),
              ),
            ]),
          ),
          const Divider(height: 1, color: Color(0xFF1E3A4A)),
          // Lignes du tableau
          ...rows.asMap().entries.map((entry) {
            final i = entry.key;
            final row = entry.value;
            final nom = row['nom'] as String;
            final isRecom = nom == typeRecom;
            final scenarios = row['scenarios'] as List<Map<String, dynamic>>;
            final isLast = i == rows.length - 1;

            return Container(
              decoration: BoxDecoration(
                color: isRecom
                    ? const Color(0xFF4CAF7D).withValues(alpha: 0.06)
                    : Colors.transparent,
                borderRadius: isLast
                    ? const BorderRadius.vertical(bottom: Radius.circular(14))
                    : BorderRadius.zero,
                border: isRecom
                    ? Border(left: BorderSide(color: const Color(0xFF4CAF7D), width: 3))
                    : null,
              ),
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Ligne titre
                  Row(children: [
                    Text(row['emoji'] as String, style: const TextStyle(fontSize: 16)),
                    const SizedBox(width: 8),
                    Expanded(
                      child: LigneFluide(children: [
                        Text(nom,
                            style: TextStyle(
                              color: isRecom ? const Color(0xFF4CAF7D) : Colors.white,
                              fontSize: 14,
                              fontWeight: isRecom ? FontWeight.bold : FontWeight.w500,
                            )),
                        if (isRecom) ...[
                          const SizedBox(width: 6),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                            decoration: BoxDecoration(
                              color: const Color(0xFF4CAF7D).withValues(alpha: 0.2),
                              borderRadius: BorderRadius.circular(4),
                            ),
                            child: const Text('✨ IA', style: TextStyle(color: Color(0xFF4CAF7D), fontSize: 10, fontWeight: FontWeight.bold)),
                          ),
                        ],
                      ]),
                    ),
                    Text(row['coteLabel'] as String,
                        style: TextStyle(
                          color: isRecom ? const Color(0xFFFFD700) : Colors.white38,
                          fontSize: 12, fontWeight: FontWeight.w600,
                        )),
                  ]),
                  const SizedBox(height: 6),
                  // Scénarios gains/pertes
                  Wrap(
                    spacing: 6, runSpacing: 4,
                    children: scenarios.map((s) {
                      final gain = (s['gain'] as num).toDouble();
                      final col = s['color'] as Color;
                      final gainStr = gain >= 0
                          ? '+${fmtEuros(gain)}€'
                          : '${fmtEuros(gain)}€';
                      return Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                        decoration: BoxDecoration(
                          color: col.withValues(alpha: 0.10),
                          borderRadius: BorderRadius.circular(6),
                          border: Border.all(color: col.withValues(alpha: 0.30)),
                        ),
                        child: RichText(
                          text: TextSpan(children: [
                            TextSpan(text: '${s['label']}  ',
                                style: const TextStyle(color: Colors.white54, fontSize: 12)),
                            TextSpan(text: gainStr,
                                style: TextStyle(color: col, fontSize: 13, fontWeight: FontWeight.bold)),
                          ]),
                        ),
                      );
                    }).toList(),
                  ),
                  if (i < rows.length - 1)
                    const Divider(height: 14, color: Color(0xFF1E3A4A)),
                ],
              ),
            );
          }),
        ],
      ),
    );
  }

  // ── Widget Conseil IA ────────────────────────────────────────────────────────

  Widget _buildConseilIA() {
    final conseil = _conseilIA;
    final emoji        = conseil['emoji']        as String;
    final label        = conseil['label']        as String;
    final raison       = conseil['raison']       as String;
    final risque       = conseil['risque']       as String;
    final risqueColor  = conseil['risqueColor']  as Color;
    final indexConseil = conseil['index']        as int;

    // ★ CORRECTION BLOC 1 (§12 / BL1-A11) — PLUS AUCUN MONTANT FABRIQUÉ.
    //
    //   AVANT : `(conseil['probabilite'] as num)` et `(conseil['gainEstime'] as num)`
    //   levaient une exception dès que la valeur était `null` (cote absente),
    //   et le `catch` du getter renvoyait alors un repli « Simple Gagnant »
    //   avec `_mise*2.5-_mise`. Trois défauts en un : un pari FAUX recommandé,
    //   un montant INVENTÉ, et l'utilisateur incapable de distinguer
    //   « inconnu » de « zéro ».
    //
    //   APRÈS : `null` est une information de premier ordre.
    //     • probabilité `null`  → « probabilité inconnue » (pas de badge chiffré) ;
    //     • gain `null`         → « montant indéterminé » (aucun chiffre) ;
    //     • `index == -1`       → abstention : aucun bouton « Appliquer ».
    final double? probabilite = (conseil['probabilite'] as num?)?.toDouble();
    // ★ NA-19 : libellé « marché ≈ x % » ou « probabilité inconnue » ; jamais
    //   « de réussite », qui présentait une cote comme une prévision.
    final String probabiliteLibelle =
        conseil['probabiliteLibelle'] as String? ?? libelleProbabiliteMarche(null);
    final double? gainEstime  = (conseil['gainEstime']  as num?)?.toDouble();
    final bool coteDisponible = conseil['coteDisponible'] as bool? ?? false;

    final isDejaApplique = indexConseil >= 0 && _typePariIndex == indexConseil;

    // Couleur de probabilité
    final probaColor = probabilite == null
        ? const Color(0xFF78909C)
        : probabilite >= 40
            ? const Color(0xFF4CAF7D)
            : probabilite >= 20
                ? const Color(0xFFFFB74D)
                : const Color(0xFFEF5350);

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [
            const Color(0xFF1A2E1A).withValues(alpha: 0.9),
            const Color(0xFF0D1B0D).withValues(alpha: 0.9),
          ],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: isDejaApplique
              ? _gold.withValues(alpha: 0.6)
              : _green.withValues(alpha: 0.4),
          width: isDejaApplique ? 1.5 : 1.0,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // ── En-tête : "Conseil IA"
          LigneFluide(children: [
            Icon(Icons.psychology, color: _gold, size: 18),
            const SizedBox(width: 6),
            Expanded(child: Text(
              'Conseil IA — Type de pari recommandé',
              style: const TextStyle(color: Colors.white70, fontSize: 13, fontWeight: FontWeight.w600),
              overflow: TextOverflow.ellipsis,
            )),
            const SizedBox(width: 6),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
              decoration: BoxDecoration(
                color: risqueColor.withValues(alpha: 0.15),
                borderRadius: BorderRadius.circular(6),
                border: Border.all(color: risqueColor.withValues(alpha: 0.4)),
              ),
              child: Text(risque,
                  style: TextStyle(color: risqueColor, fontSize: 10, fontWeight: FontWeight.bold)),
            ),
          ]),
          const SizedBox(height: 10),

          // ── Type recommandé + probabilité
          Row(children: [
            Container(
              width: 44, height: 44,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: _gold.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: _gold.withValues(alpha: 0.3)),
              ),
              child: Text(emoji, style: const TextStyle(fontSize: 20)),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(label,
                      style: const TextStyle(
                          color: Colors.white, fontWeight: FontWeight.bold, fontSize: 16)),
                  const SizedBox(height: 4),
                  // NA-19-RANGEE-BADGE — `Wrap` et non `Row` (même motif).
                  Wrap(spacing: 8, runSpacing: 2, crossAxisAlignment: WrapCrossAlignment.center, children: [
                    // Badge probabilité — « inconnue » plutôt qu'un chiffre faux.
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                      decoration: BoxDecoration(
                        color: probaColor.withValues(alpha: 0.15),
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Text(
                        probabiliteLibelle,
                        style: TextStyle(color: probaColor, fontSize: 11, fontWeight: FontWeight.bold),
                      ),
                    ),
                    // Gain estimé — « indéterminé » plutôt qu'un montant inventé.
                    Text(
                      gainEstime == null
                          ? (coteDisponible
                              ? 'montant indéterminé'
                              : 'montant indéterminé (cote absente)')
                          : (gainEstime > 0
                              ? '+${fmtEuros(gainEstime)} € estimé'
                              : '${fmtEuros(gainEstime)} € estimé'),
                      style: TextStyle(
                        color: gainEstime == null
                            ? const Color(0xFF78909C)
                            : (gainEstime > 0 ? _gold : const Color(0xFFEF5350)),
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ]),
                ],
              ),
            ),
          ]),
          const SizedBox(height: 10),

          // ── Explication de l'IA
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.04),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Text(
              raison,
              style: const TextStyle(color: Colors.white60, fontSize: 12, height: 1.4),
            ),
          ),
          const SizedBox(height: 10),

          // ── Bouton "Appliquer ce conseil"
          //
          // ★ BLOC 1 : en ABSTENTION (`indexConseil == -1`), aucun bouton
          //   n'est proposé — appliquer « À surveiller » n'a aucun sens.
          if (indexConseil < 0)
            Container(
              padding: const EdgeInsets.symmetric(vertical: 10),
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.04),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(
                    color: const Color(0xFF78909C).withValues(alpha: 0.4)),
              ),
              child: const Text(
                'Aucun pari conseillé sur cette course',
                style: TextStyle(
                    color: Color(0xFFB0BEC5),
                    fontSize: 12,
                    fontWeight: FontWeight.w600),
              ),
            )
          else
          SizedBox(
            width: double.infinity,
            child: isDejaApplique
                ? Container(
                    padding: const EdgeInsets.symmetric(vertical: 10),
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: _gold.withValues(alpha: 0.1),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: _gold.withValues(alpha: 0.4)),
                    ),
                    child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                      Icon(Icons.check_circle, color: _gold, size: 16),
                      const SizedBox(width: 6),
                      Text('Type "$label" déjà sélectionné',
                          style: TextStyle(color: _gold, fontSize: 13, fontWeight: FontWeight.bold)),
                    ]),
                  )
                : ElevatedButton.icon(
                    icon: const Icon(Icons.auto_fix_high, size: 16),
                    label: Text('Appliquer : $label',
                        style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: _dgreen,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 10),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                    ),
                    onPressed: () => setState(() => _typePariIndex = indexConseil),
                  ),
          ),
        ],
      ),
    );
  }

  // ── Onglet 2 : Sites de paris ────────────────────────────────────────────────

  Widget _buildTabBookmakers(ScrollController sheetCtrl, double bottomPad) {
    final cote = _coteAffichee;
    final cotes = BookmakerService.getCotesTriees(cote);
    final extraBottom = 80.0 + bottomPad;

    return ListView(
      controller: sheetCtrl,
      padding: EdgeInsets.fromLTRB(18, 14, 18, extraBottom),
      physics: const AlwaysScrollableScrollPhysics(),
      children: [
        // Header
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            gradient: LinearGradient(
              colors: [const Color(0xFF1A3A5C), const Color(0xFF0D1B2A)],
            ),
            borderRadius: BorderRadius.circular(14),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                '🏦 Où parier en ligne ?',
                style: TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 6),
              Text(
                _chevalSelectionne != null
                    ? 'Meilleure cote pour ${_chevalSelectionne!.nom} (N°${_chevalSelectionne!.numero})'
                    : 'Choisissez votre site de paris préféré',
                style: const TextStyle(color: Colors.white54, fontSize: 14),
              ),
              if (cote > 1) ...[
                const SizedBox(height: 8),
                Row(children: [
                  const Icon(Icons.info_outline, color: Colors.white38, size: 13),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      'Cotes estimées basées sur la cote PMU ×${cote.toStringAsFixed(1)}. Les cotes réelles peuvent varier.',
                      style: const TextStyle(color: Colors.white38, fontSize: 14),
                    ),
                  ),
                ]),
              ],
            ],
          ),
        ),
        const SizedBox(height: 14),

        // Carte PMU — toujours en premier
        _buildBookmakerCard(
          BookmakerCote(
            bookmaker: const BookmakerInfo(
              nom: 'PMU',
              emoji: '🇫🇷',
              couleur: 0xFF1B5E20,
              facteurMarge: 1.00,
              urlBase: 'https://www.pmu.fr',
              urlApp: 'https://www.pmu.fr/turf/offre/courses',
              description: 'Opérateur officiel français',
              bonus: '',
            ),
            cote: cote,
            isMeilleure: false,
          ),
          horseName: _chevalSelectionne?.nom,
          isPmu: true,
        ),
        const SizedBox(height: 8),

        // Comparateur cotes (si cote disponible)
        if (cote > 1 && cotes.isNotEmpty) ...[
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: BoxDecoration(
              color: _gold.withValues(alpha: 0.08),
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: _gold.withValues(alpha: 0.3)),
            ),
            child: Row(children: [
              const Text('⚡', style: TextStyle(fontSize: 14)),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Meilleure cote : ${cotes.first.cote.toStringAsFixed(2)} chez ${cotes.first.bookmaker.nom} — soit +${BookmakerService.bonusCoteVsPmu(cote, cotes.first.cote).toStringAsFixed(0)}% vs PMU',
                  style: const TextStyle(color: _gold, fontSize: 14, fontWeight: FontWeight.w600),
                ),
              ),
            ]),
          ),
          const SizedBox(height: 10),
        ],

        // Autres bookmakers
        ...cotes.map((bc) => Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: _buildBookmakerCard(bc, horseName: _chevalSelectionne?.nom),
        )),

        const SizedBox(height: 10),
        const Divider(color: Colors.white12),
        const SizedBox(height: 8),
        const Text(
          '⚠️ Pariez de manière responsable. Les paris comportent des risques de perte.',
          style: TextStyle(color: Colors.white24, fontSize: 13),
          textAlign: TextAlign.center,
        ),
      ],
    );
  }

  Widget _buildBookmakerCard(BookmakerCote bc, {String? horseName, bool isPmu = false}) {
    final bm = bc.bookmaker;
    final bmColor = Color(bm.couleur);
    final gain = (bc.cote * _mise) - _mise;

    return GestureDetector(
      onTap: () => _ouvrirBookmaker(bm, horseName),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: bc.isMeilleure
              ? bmColor.withValues(alpha: 0.18)
              : _card,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: bc.isMeilleure
                ? bmColor.withValues(alpha: 0.6)
                : isPmu
                    ? Colors.white.withValues(alpha: 0.15)
                    : Colors.white.withValues(alpha: 0.08),
            width: bc.isMeilleure ? 1.5 : 1.0,
          ),
        ),
        child: Row(children: [
          // Emoji + couleur
          Container(
            width: 42, height: 42,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: bmColor.withValues(alpha: 0.2),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: bmColor.withValues(alpha: 0.4)),
            ),
            child: Text(bm.emoji, style: const TextStyle(fontSize: 20)),
          ),
          const SizedBox(width: 12),
          // Nom + description
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(children: [
                  Text(
                    bm.nom,
                    style: TextStyle(
                      color: bc.isMeilleure ? bmColor : Colors.white,
                      fontWeight: FontWeight.bold,
                      fontSize: 15,
                    ),
                  ),
                  if (bc.isMeilleure) ...[
                    const SizedBox(width: 6),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                      decoration: BoxDecoration(
                        color: _gold.withValues(alpha: 0.2),
                        borderRadius: BorderRadius.circular(4),
                        border: Border.all(color: _gold.withValues(alpha: 0.5)),
                      ),
                      child: const Text('MEILLEURE COTE', style: TextStyle(color: _gold, fontSize: 14, fontWeight: FontWeight.bold)),
                    ),
                  ],
                ]),
                Text(bm.description, style: const TextStyle(color: Colors.white38, fontSize: 14)),
                if (bm.bonus.isNotEmpty)
                  Text('🎁 ${bm.bonus}', style: TextStyle(color: bmColor, fontSize: 14, fontWeight: FontWeight.w600)),
              ],
            ),
          ),
          // Cote + gain estimé
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              if (bc.cote > 1)
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                  decoration: BoxDecoration(
                    color: bmColor.withValues(alpha: 0.15),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: bmColor.withValues(alpha: 0.4)),
                  ),
                  child: Text(
                    'c.${bc.cote.toStringAsFixed(2)}',
                    style: TextStyle(
                      color: bmColor,
                      fontWeight: FontWeight.bold,
                      fontSize: 15,
                    ),
                  ),
                ),
              const SizedBox(height: 4),
              if (bc.cote > 1 && _mise > 0)
                Text(
                  '+${fmtEuros(gain)}€',
                  style: const TextStyle(color: Colors.white38, fontSize: 14),
                ),
              const SizedBox(height: 4),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                decoration: BoxDecoration(
                  color: bmColor.withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: bmColor.withValues(alpha: 0.4)),
                ),
                child: Row(children: [
                  const Text('Parier', style: TextStyle(color: Colors.white70, fontSize: 14, fontWeight: FontWeight.w600)),
                  const SizedBox(width: 4),
                  Icon(Icons.open_in_new, color: bmColor, size: 13),
                ]),
              ),
            ],
          ),
        ]),
      ),
    );
  }

  // ── Onglet 3 : Calculateur de gains ─────────────────────────────────────────

  Widget _buildTabCalculateur(ScrollController sheetCtrl, double bottomPad) {
    final coteG = _coteGagnant;
    final nb    = _nbPartants;
    final cotes3 = _getCotes3();
    final cotes4 = _getCotes4();
    final cotes5 = _getCotes5();

    final results = [
      GainCalculator.simpleGagnant(_mise, coteG),
      GainCalculator.place(_mise, coteG, nb),
      GainCalculator.gagnantEtPlace(_mise, coteG, nb),
      GainCalculator.tierce(_mise, cotes3, nb),
      GainCalculator.quarte(_mise, cotes4, nb),
      GainCalculator.quinte(_mise, cotes5, nb),
    ];

    final extraBottomCalc = 80.0 + bottomPad;
    return ListView(
      controller: sheetCtrl,
      padding: EdgeInsets.fromLTRB(18, 14, 18, extraBottomCalc),
      physics: const AlwaysScrollableScrollPhysics(),
      children: [
        // Header calculateur
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            gradient: LinearGradient(
              colors: [const Color(0xFF1A2F5A), const Color(0xFF0D1B2A)],
            ),
            borderRadius: BorderRadius.circular(14),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('📊 Calculateur de gains PMU', style: TextStyle(color: Colors.white, fontSize: 15, fontWeight: FontWeight.bold)),
              const SizedBox(height: 6),
              Text(
                'Mise actuelle : $_miseAffichee — Cote Gagnant : ×${_coteGagnant.toStringAsFixed(2)} — Cote Placé : ×${_cotePlacee.toStringAsFixed(2)}',
                style: const TextStyle(color: Colors.white60, fontSize: 14),
              ),
              const SizedBox(height: 4),
              const Text(
                'Gains estimatifs calculés sur les cotes PMU lues avant le départ. Les gains réels dépendent du rapport PMU définitif.',
                style: TextStyle(color: Colors.white38, fontSize: 14),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),

        // Mise rapide
        const Text('Modifier la mise :', style: TextStyle(color: Colors.white60, fontSize: 13)),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8, runSpacing: 8,
          children: [2.0, 5.0, 10.0, 20.0, 50.0, 100.0].map((v) {
            final sel = (_mise - v).abs() < 0.5;
            return GestureDetector(
              onTap: () => setState(() => _mise = v),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 120),
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                decoration: BoxDecoration(
                  color: sel ? _gold.withValues(alpha: 0.2) : _card,
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: sel ? _gold : Colors.white.withValues(alpha: 0.15), width: sel ? 1.5 : 1.0),
                ),
                child: Text(
                  '${v.toInt()} €',
                  style: TextStyle(color: sel ? _gold : Colors.white60, fontWeight: sel ? FontWeight.bold : FontWeight.normal, fontSize: 13),
                ),
              ),
            );
          }).toList(),
        ),
        const SizedBox(height: 16),

        // Résultats par type de pari
        ...results.map((r) => _buildGainResultCard(r)),

        const SizedBox(height: 12),
        const Divider(color: Colors.white12),
        const SizedBox(height: 8),
        Container(
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(
            color: const Color(0xFF1A2F1A).withValues(alpha: 0.5),
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: const Color(0xFF2E7D52).withValues(alpha: 0.4)),
          ),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Text('ℹ️ ', style: TextStyle(fontSize: 14)),
            const Expanded(child: Text(
              'Simple Gagnant : cote PMU lue avant le départ (ce n\'est pas le rapport définitif).\n'
              'Simple Placé : cote estimée à partir de la cote Gagnant.\n'
              'Tiercé/Quarté/Quinté : bandes empiriques observées sur des dividendes officiels du 01/10 au 31/10/2026 (72 courses). Ce sont des quantiles historiques p10–p90, PAS une prévision du gain de la prochaine course, NI un intervalle de confiance. Le dividende exact est fixé par PMU après la course et récupéré automatiquement.\n'
              '$kMentionProbabilitesMarche',
              style: TextStyle(color: Colors.white54, fontSize: 12),
            )),
          ]),
        ),
      ],
    );
  }

  Widget _buildGainResultCard(GainResult r) {
    final isPositif = r.gainNet > 0;
    // ★ NA-19 : probabilité implicite du marché pour CE type de pari, sur les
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

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: _card,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: isPositif
              ? _green.withValues(alpha: 0.3)
              : Colors.white.withValues(alpha: 0.1),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          LigneFluide(children: [
            // Emoji + label type
            Container(
              width: 40, height: 40,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: isPositif
                    ? _dgreen.withValues(alpha: 0.2)
                    : Colors.white.withValues(alpha: 0.05),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Text(r.typeEmoji, style: const TextStyle(fontSize: 20)),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(r.typeLabel,
                    style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 14)),
                // NA-19-RANGEE-BADGE — `Wrap` et non `Row` : le libellé de
                // probabilité (« marché ≈ 76 % (3 premières places) ») est plus
                // long que l'ancien ; en `Row` la rangée débordait (mesuré).
                Wrap(spacing: 6, runSpacing: 2, crossAxisAlignment: WrapCrossAlignment.center, children: [
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                    decoration: BoxDecoration(
                      color: probColor.withValues(alpha: 0.15),
                      borderRadius: BorderRadius.circular(4),
                    ),
                    child: Text(probaMarche.libelle,
                        style: TextStyle(color: probColor, fontSize: 11)),
                  ),
                  Text('Mise : ${r.mise.toStringAsFixed(0)}€',
                      style: const TextStyle(color: Colors.white38, fontSize: 11)),
                  if (r.type == TypePariCalc.gagnantEtPlace)
                    const Text(' (×2)',
                        style: TextStyle(color: Color(0xFFFFB74D), fontSize: 11, fontWeight: FontWeight.bold)),
                ]),
              ]),
            ),
            // Gain principal (bande empirique pour combinés, gain exact pour simples)
            Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
              if (r.estFourchette) ...[
                Text(
                  r.labelFourchetteDesordre,
                  style: const TextStyle(color: Color(0xFFFFB74D), fontWeight: FontWeight.bold, fontSize: 13),
                ),
                // ★ PC-08 — « fourchette » laissait croire à des bornes garanties.
                //   Ce sont des quantiles OBSERVÉS : on le dit sur l'étiquette.
                const Text('observé (p10→p90)', style: TextStyle(color: Colors.white30, fontSize: 10)),
              ] else ...[
                Text(
                  GainCalculator.formatGain(r.gainNet),
                  style: TextStyle(
                    color: isPositif ? _gold : const Color(0xFFEF5350),
                    fontWeight: FontWeight.bold, fontSize: 18,
                  ),
                ),
                Text('×${r.coteUtilisee.toStringAsFixed(2)}',
                    style: const TextStyle(color: Colors.white38, fontSize: 11)),
              ],
            ]),
          ]),

          // ── Scénarios détaillés selon le type
          if (r.type == TypePariCalc.gagnantEtPlace && r.gainSiPlace != null) ...[
            const SizedBox(height: 8),
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.04),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Column(children: [
                _cardScenarioRow('🏆 Si 1er (Gagnant+Placé)', GainCalculator.formatGain(r.gainNet), Colors.greenAccent),
                _cardScenarioRow('🥈 Si 2e/3e (Placé seul)',  GainCalculator.formatGain(r.gainSiPlace!),
                    r.gainSiPlace! >= 0 ? const Color(0xFFFFB74D) : const Color(0xFFEF5350)),
                _cardScenarioRow('❌ Si 4e+', GainCalculator.formatGain(r.scenarioPessimiste), const Color(0xFFEF5350)),
              ]),
            ),
          ] else if (r.estFourchette && (r.type == TypePariCalc.tierce || r.type == TypePariCalc.quarte || r.type == TypePariCalc.quinte)) ...[
            const SizedBox(height: 8),
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.04),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: const Color(0xFFFFB74D).withValues(alpha: 0.25)),
              ),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [
                  const Text('⚠️ ', style: TextStyle(fontSize: 12)),
                  const Expanded(child: Text('Dividende fixé par PMU après la course',
                      style: TextStyle(color: Color(0xFFFFB74D), fontSize: 11, fontWeight: FontWeight.bold))),
                ]),
                const SizedBox(height: 6),
                // Dans l'ordre
                _cardScenarioFourchette(
                  '🏆 Dans l\'ordre',
                  r.labelFourchetteOrdre,
                  Colors.greenAccent,
                ),
                const SizedBox(height: 2),
                // Dans le désordre
                _cardScenarioFourchette(
                  '🥈 Dans le désordre',
                  r.labelFourchetteDesordre,
                  const Color(0xFFFFB74D),
                ),
                // Bonus 4/5 pour Quinté
                if (r.type == TypePariCalc.quinte && r.fourchetteMin4sur5 != null) ...[
                  const SizedBox(height: 2),
                  _cardScenarioFourchette(
                    '⭐ Consolation 4/5',
                    r.labelFourchette4sur5,
                    const Color(0xFF64B5F6),
                  ),
                ],
                const SizedBox(height: 2),
                _cardScenarioRow('❌ Perdu', GainCalculator.formatGain(r.scenarioPessimiste), const Color(0xFFEF5350)),
                const SizedBox(height: 4),
                // ★ PC-08 — la mention dit exactement ce que ces montants sont.
                const Text(GainCalculator.kMentionBandeEmpirique,
                    style: TextStyle(color: Colors.white38, fontSize: 10)),
                const SizedBox(height: 2),
                const Text('Récupération automatique du vrai dividende PMU après l\'arrivée.',
                    style: TextStyle(color: Colors.white24, fontSize: 10)),
              ]),
            ),
          ],
        ],
      ),
    );
  }

  Widget _cardScenarioRow(String label, String val, Color color) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
        Expanded(child: Text(label, style: const TextStyle(color: Colors.white54, fontSize: 12))),
        Text(val, style: TextStyle(color: color, fontWeight: FontWeight.bold, fontSize: 12)),
      ]),
    );
  }

  /// Affiche une ligne fourchette min → max pour les paris combinés
  Widget _cardScenarioFourchette(String label, String fourchette, Color color) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: LigneFluide(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
        Expanded(child: Text(label, style: const TextStyle(color: Colors.white54, fontSize: 12))),
        Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
          Text(fourchette, style: TextStyle(color: color, fontWeight: FontWeight.bold, fontSize: 12)),
          const Text('estimé PMU', style: TextStyle(color: Colors.white24, fontSize: 9)),
        ]),
      ]),
    );
  }

  // ── Sélection manuelle de numéros (Tiercé / Quarté+ / Quinté+) ─────────────

  Widget _buildSelectionManuelleHeader() {
    final typePari = _typesPari[_typePariIndex];
    final nbReq    = _nbChevauxRequis;
    final nbSel    = _modeManuel ? _numerosManuelsSel.length : _numerosFinaux.length;
    final autoNums = _numerosFinaux;

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: const Color(0xFF111F30),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: _modeManuel
              ? _gold.withValues(alpha: 0.6)
              : _green.withValues(alpha: 0.4),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // En-tête avec toggle
          Row(children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              decoration: BoxDecoration(
                color: _gold.withValues(alpha: 0.15),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Text(
                '🎯 $typePari — $nbReq chevaux',
                style: const TextStyle(color: _gold, fontWeight: FontWeight.bold, fontSize: 13),
              ),
            ),
            const Spacer(),
            // Toggle auto/manuel
            GestureDetector(
              onTap: () => setState(() {
                _modeManuel = !_modeManuel;
                if (!_modeManuel) _numerosManuelsSel.clear();
              }),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                decoration: BoxDecoration(
                  color: _modeManuel
                      ? _gold.withValues(alpha: 0.20)
                      : _dgreen.withValues(alpha: 0.25),
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(
                    color: _modeManuel ? _gold : _green,
                  ),
                ),
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  Icon(
                    _modeManuel ? Icons.edit : Icons.auto_awesome,
                    size: 14,
                    color: _modeManuel ? _gold : _green,
                  ),
                  const SizedBox(width: 5),
                  Text(
                    _modeManuel ? 'Manuel' : 'Auto IA',
                    style: TextStyle(
                      color: _modeManuel ? _gold : _green,
                      fontSize: 13,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ]),
              ),
            ),
          ]),
          const SizedBox(height: 10),

          if (!_modeManuel) ...[
            // Affichage auto IA
            Row(children: [
              const Icon(Icons.auto_awesome, color: Color(0xFF00C853), size: 15),
              const SizedBox(width: 6),
              const Text('Sélection IA automatique :', style: TextStyle(color: Colors.white60, fontSize: 13)),
            ]),
            const SizedBox(height: 6),
            Wrap(
              spacing: 8, runSpacing: 6,
              children: autoNums.asMap().entries.map((entry) {
                final i = entry.key;
                final n = entry.value;
                final colors = [_gold, _green, const Color(0xFF42A5F5),
                    const Color(0xFFFF9800), const Color(0xFFCE93D8)];
                final col = colors[i % colors.length];
                return Container(
                  width: 40, height: 40,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: col.withValues(alpha: 0.2),
                    shape: BoxShape.circle,
                    border: Border.all(color: col, width: 2),
                  ),
                  child: Text('$n', style: TextStyle(color: col, fontWeight: FontWeight.bold, fontSize: 15)),
                );
              }).toList(),
            ),
            const SizedBox(height: 6),
            Text(
              'Appuyez sur "Manuel" pour choisir vos propres numéros',
              style: TextStyle(color: Colors.white30, fontSize: 11),
            ),
          ] else ...[
            // Sélection manuelle - compteur
            Row(children: [
              const Icon(Icons.touch_app, color: _gold, size: 15),
              const SizedBox(width: 6),
              Text(
                'Sélectionnez exactement $nbReq numéros ($nbSel/$nbReq) :',
                style: TextStyle(
                  color: nbSel == nbReq ? _green : _gold,
                  fontSize: 13,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ]),
            if (_numerosManuelsSel.length > nbReq) ...[
              const SizedBox(height: 4),
              Text(
                '⚠️ Trop de numéros — les $nbReq premiers seront utilisés',
                style: const TextStyle(color: Colors.orange, fontSize: 11),
              ),
            ],
          ],
        ],
      ),
    );
  }

  Widget _buildGrilleNumeros() {
    final partants  = widget.course.partants;
    final partIAMap = {
      for (final p in widget.course.partantsParRangIA) p.numero: p
    };
    final nbReq = _nbChevauxRequis;

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: const Color(0xFF0D1B2A),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: _gold.withValues(alpha: 0.3)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Boutons rapides
          Row(children: [
            Expanded(
              child: OutlinedButton.icon(
                onPressed: () => setState(() {
                  _numerosManuelsSel.clear();
                  // Pré-remplir avec le top IA
                  for (final p in widget.course.partantsParRangIA.take(nbReq)) {
                    final n = int.tryParse(p.numero);
                    if (n != null) _numerosManuelsSel.add(n);
                  }
                }),
                icon: const Icon(Icons.auto_awesome, size: 13),
                label: const Text('Remplir IA', style: TextStyle(fontSize: 12)),
                style: OutlinedButton.styleFrom(
                  foregroundColor: _green,
                  side: BorderSide(color: _green.withValues(alpha: 0.5)),
                  padding: const EdgeInsets.symmetric(vertical: 6),
                ),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: OutlinedButton.icon(
                onPressed: () => setState(() => _numerosManuelsSel.clear()),
                icon: const Icon(Icons.clear, size: 13),
                label: const Text('Tout effacer', style: TextStyle(fontSize: 12)),
                style: OutlinedButton.styleFrom(
                  foregroundColor: Colors.red,
                  side: BorderSide(color: Colors.red.withValues(alpha: 0.3)),
                  padding: const EdgeInsets.symmetric(vertical: 6),
                ),
              ),
            ),
          ]),
          const SizedBox(height: 12),
          // Grille de tous les numéros
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: partants.map((p) {
              final num     = int.tryParse(p.numero) ?? 0;
              final isSelec = _numerosManuelsSel.contains(num);
              final rang    = partIAMap[p.numero]?.rang ?? 99;
              final score   = partIAMap[p.numero]?.scoreIA ?? 0;
              final isTop3  = rang <= 3;
              final isTop5  = rang <= 5;

              // Couleur de fond selon le rang IA
              Color ringColor;
              if (isSelec) {
                ringColor = _gold;
              } else if (isTop3) {
                ringColor = _green;
              } else if (isTop5) {
                ringColor = const Color(0xFF42A5F5);
              } else {
                ringColor = Colors.white24;
              }

              return GestureDetector(
                onTap: () {
                  setState(() {
                    if (isSelec) {
                      _numerosManuelsSel.remove(num);
                    } else {
                      _numerosManuelsSel.add(num);
                    }
                  });
                },
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 200),
                  width: 52,
                  height: 58,
                  decoration: BoxDecoration(
                    color: isSelec
                        ? _gold.withValues(alpha: 0.25)
                        : isTop3
                            ? _green.withValues(alpha: 0.12)
                            : const Color(0xFF111F30),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(
                      color: ringColor,
                      width: isSelec ? 2.5 : 1.5,
                    ),
                    boxShadow: isSelec
                        ? [BoxShadow(color: _gold.withValues(alpha: 0.3), blurRadius: 8)]
                        : null,
                  ),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      // Numéro
                      Text(
                        p.numero,
                        style: TextStyle(
                          color: isSelec ? _gold : Colors.white,
                          fontWeight: FontWeight.bold,
                          fontSize: 17,
                        ),
                      ),
                      // Badge rang IA
                      if (isTop3)
                        Text(
                          rang == 1 ? '⭐IA' : rang == 2 ? '2nd' : '3rd',
                          style: TextStyle(
                            color: isSelec ? _gold : _green,
                            fontSize: 9,
                            fontWeight: FontWeight.bold,
                          ),
                        )
                      else if (score > 0)
                        Text(
                          score.toStringAsFixed(0),
                          style: TextStyle(
                            color: isSelec ? _gold.withValues(alpha: 0.8) : Colors.white30,
                            fontSize: 9,
                          ),
                        ),
                    ],
                  ),
                ),
              );
            }).toList(),
          ),
          const SizedBox(height: 10),
          // Récapitulatif de sélection
          if (_numerosManuelsSel.isNotEmpty) ...[
            const Divider(color: Colors.white12),
            Row(children: [
              const Text('Votre combinaison : ', style: TextStyle(color: Colors.white54, fontSize: 12)),
              Expanded(
                child: Wrap(
                  spacing: 4,
                  children: _numerosManuelsSel.toList()
                      .take(nbReq)
                      .map((n) => Container(
                        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                        decoration: BoxDecoration(
                          color: _gold.withValues(alpha: 0.2),
                          borderRadius: BorderRadius.circular(6),
                          border: Border.all(color: _gold.withValues(alpha: 0.5)),
                        ),
                        child: Text('N°$n', style: const TextStyle(color: _gold, fontSize: 11, fontWeight: FontWeight.bold)),
                      )).toList(),
                ),
              ),
            ]),
          ],
        ],
      ),
    );
  }

  // ── Sélecteur de type de pari ────────────────────────────────────────────────

  Widget _buildTypePariSelector() {
    // Cotes à afficher sous chaque bouton de type
    String coteLabelForType(String type) {
      switch (type) {
        case 'Simple Gagnant':  return '×${_coteGagnant.toStringAsFixed(1)}';
        case 'Simple Placé':   return '×${_cotePlacee.toStringAsFixed(1)}';
        case 'Gagnant+Placé':   return 'mise ×2';
        case 'Couplé Gagnant':  return '2 chevaux';
        case 'Couplé Placé':    return '2 chevaux';
        case 'Tiercé':          return 'combi 3';
        case 'Quarté+':         return 'combi 4';
        case 'Quinté+':         return 'combi 5';
        default:                return '';
      }
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text('Type de pari', style: TextStyle(color: Colors.white70, fontSize: 13, fontWeight: FontWeight.w600)),
        const SizedBox(height: 8),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: List.generate(_typesPari.length, (i) {
              final sel = i == _typePariIndex;
              final coteLabel = coteLabelForType(_typesPari[i]);
              return GestureDetector(
                // ★ R13 : changer de type RÉINITIALISE l'ordre saisi. Un ordre
                //   de pronostic construit pour un Tiercé (3 chevaux) n'a aucun
                //   sens transporté vers un Quinté+ (5 chevaux).
                onTap: () => setState(() {
                  _typePariIndex = i;
                  _ordrePronostic.clear();
                }),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 120),
                  margin: const EdgeInsets.only(right: 8),
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
                  decoration: BoxDecoration(
                    color: sel ? _dgreen.withValues(alpha: 0.25) : _card,
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(
                      color: sel ? _green : Colors.white.withValues(alpha: 0.15),
                      width: sel ? 1.5 : 1.0,
                    ),
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        _typesPari[i],
                        style: TextStyle(
                          color: sel ? _green : Colors.white54,
                          fontWeight: sel ? FontWeight.bold : FontWeight.normal,
                          fontSize: 13,
                        ),
                      ),
                      if (coteLabel.isNotEmpty) ...[
                        const SizedBox(height: 2),
                        Text(
                          coteLabel,
                          style: TextStyle(
                            color: sel ? _gold : Colors.white30,
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              );
            }),
          ),
        ),
        // ★ R13 — ORDONNANCEMENT DU PRONOSTIC.
        //
        //   Pour Tiercé / Quarté+ / Quinté+, le PMU demande de désigner les
        //   chevaux « dans l'ordre d'arrivée » (guide officiel). Le parieur ne
        //   choisit donc PAS entre un rapport Ordre et un rapport Désordre :
        //   c'est la comparaison entre son ordre et l'arrivée officielle qui
        //   décide du rapport applicable (Ordre, Désordre, Bonus 4sur5, Bonus 3).
        //
        //   On offre donc ici ce que le PMU attend réellement : l'ordre du
        //   pronostic. Aucun bouton de variante n'est présenté.
        if (_ordonnancementRequis) ...[
          const SizedBox(height: 10),
          Text(
            'Ordre de votre pronostic (1er → ${_nbChevauxRequis}e)',
            style: const TextStyle(color: Colors.white54, fontSize: 12),
          ),
          const SizedBox(height: 6),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              // Numéros retenus, dans l'ordre choisi (ou à choisir).
              for (var i = 0; i < _nbChevauxRequis; i++)
                _ordreSlot(i),
              // Numéros joués mais pas encore placés dans l'ordre.
              for (final n in _numerosFinaux)
                if (!_ordrePronostic.contains(n))
                  GestureDetector(
                    onTap: () => setState(() {
                      if (_ordrePronostic.length < _nbChevauxRequis) {
                        _ordrePronostic.add(n);
                      }
                    }),
                    child: _ordreChip('N°$n', actif: false),
                  ),
            ],
          ),
          // Signalement factuel : tant que l'ordre n'est pas complet, on le dit.
          if (_numerosDansOrdreCapture == null)
            const Padding(
              padding: EdgeInsets.only(top: 6),
              child: Text(
                'Ordre incomplet : le rapport Ordre ne pourra pas être établi. '
                'Les autres rapports (Désordre, Bonus) restent possibles.',
                style: TextStyle(color: Color(0xFFFFA726), fontSize: 11),
              ),
            ),
        ],
      ],
    );
  }

  /// ★ R13 — Une case d'ordre (1er, 2e, 3e…). Vide ou remplie.
  /// Un appui sur une case remplie libère sa position ; les suivantes
  /// remontent, pour que l'ordre reste toujours contigu.
  Widget _ordreSlot(int index) {
    final rempli = index < _ordrePronostic.length;
    final numero = rempli ? _ordrePronostic[index] : null;
    return GestureDetector(
      onTap: rempli
          ? () => setState(() => _ordrePronostic.removeAt(index))
          : null,
      child: _ordreChip(
        numero == null ? '${index + 1}er' : '${index + 1}. N°$numero',
        actif: rempli,
      ),
    );
  }

  Widget _ordreChip(String texte, {required bool actif}) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: actif ? _dgreen.withValues(alpha: 0.25) : _card,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: actif ? _green : Colors.white.withValues(alpha: 0.15),
        ),
      ),
      child: Text(
        texte,
        style: TextStyle(
          color: actif ? _green : Colors.white54,
          fontSize: 12,
          fontWeight: actif ? FontWeight.bold : FontWeight.normal,
        ),
      ),
    );
  }

  // ── Accès rapide bookmakers avec cotes ──────────────────────────────────────

  Widget _buildAccesRapideBookmakers() {
    // Récupérer les cotes estimées pour le cheval sélectionné
    final coteRef = _coteAffichee;
    final cotes = BookmakerService.getCotesTriees(coteRef);

    // Données des bookmakers avec URL
    final bmUrls = {
      'PMU':       'https://www.pmu.fr/turf/offre/courses',
      'Betclic':   'https://www.betclic.fr/hippisme-s7',
      'Winamax':   'https://www.winamax.fr/paris-sportifs/sports/16',
      'Unibet':    'https://www.unibet.fr/sport/horse-racing',
      'ZEbet':     'https://www.zebet.fr/fr/sport/52-horse_racing',
      'ParionsSport': 'https://www.enligne.parionssport.fdj.fr/paris-hippiques',
    };

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        LigneFluide(children: [
          const Icon(Icons.compare_arrows, color: Colors.white38, size: 13),
          const SizedBox(width: 6),
          const Text('Cotes estimées — Parier maintenant',
              style: TextStyle(color: Colors.white54, fontSize: 14, fontWeight: FontWeight.w600)),
        ]),
        const SizedBox(height: 8),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: cotes.map((bc) {
              final url = bmUrls[bc.bookmaker.nom] ?? bc.bookmaker.urlBase;
              final col = Color(bc.bookmaker.couleur);
              return GestureDetector(
                onTap: () async {
                  final uri = Uri.parse(url);
                  if (await canLaunchUrl(uri)) launchUrl(uri, mode: LaunchMode.externalApplication);
                },
                child: Container(
                  margin: const EdgeInsets.only(right: 8),
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                  decoration: BoxDecoration(
                    color: bc.isMeilleure
                        ? const Color(0xFFFFD700).withValues(alpha: 0.12)
                        : col.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: bc.isMeilleure
                          ? const Color(0xFFFFD700).withValues(alpha: 0.7)
                          : col.withValues(alpha: 0.35),
                      width: bc.isMeilleure ? 1.5 : 1.0,
                    ),
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Row(children: [
                        Text(bc.bookmaker.emoji, style: const TextStyle(fontSize: 13)),
                        const SizedBox(width: 4),
                        Text(bc.bookmaker.nom,
                            style: TextStyle(
                                color: bc.isMeilleure ? const Color(0xFFFFD700) : col,
                                fontSize: 14,
                                fontWeight: FontWeight.bold)),
                        if (bc.isMeilleure) ...[
                          const SizedBox(width: 4),
                          const Icon(Icons.star, color: Color(0xFFFFD700), size: 10),
                        ],
                        const SizedBox(width: 4),
                        Icon(Icons.open_in_new, color: Colors.white30, size: 10),
                      ]),
                      const SizedBox(height: 3),
                      Text(
                        '×${bc.cote.toStringAsFixed(2)}',
                        style: TextStyle(
                            color: bc.isMeilleure
                                ? const Color(0xFFFFD700)
                                : const Color(0xFF4CAF7D),
                            fontSize: 13,
                            fontWeight: FontWeight.bold),
                      ),
                    ],
                  ),
                ),
              );
            }).toList(),
          ),
        ),
      ],
    );
  }

  // ── Sélecteur de cheval ──────────────────────────────────────────────────────

  Widget _buildChevalSelector() {
    final partants = widget.course.partantsParRangIA;
    if (partants.isEmpty) return const SizedBox.shrink();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text('Cheval sélectionné', style: TextStyle(color: Colors.white70, fontSize: 14, fontWeight: FontWeight.w600)),
        const SizedBox(height: 8),
        ...partants.take(5).map((p) {
          final isSel = _chevalSelectionne?.numero == p.numero;
          final rang = p.rang;
          Color rangColor;
          String rangLabel;
          if (rang == 1) { rangColor = _gold; rangLabel = '⭐ Favori IA'; }
          else if (rang == 2) { rangColor = _green; rangLabel = '✅ 2ème choix'; }
          else if (rang == 3) { rangColor = const Color(0xFF42A5F5); rangLabel = '3ème choix'; }
          else { rangColor = Colors.white38; rangLabel = '$rangème'; }

          return GestureDetector(
            onTap: () => setState(() => _chevalSelectionne = p),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 150),
              margin: const EdgeInsets.only(bottom: 7),
              padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 10),
              decoration: BoxDecoration(
                color: isSel ? _dgreen.withValues(alpha: 0.25) : _card,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: isSel ? _green : Colors.white.withValues(alpha: 0.1),
                  width: isSel ? 1.5 : 1.0,
                ),
              ),
              child: Row(children: [
                Container(
                  width: 30, height: 30,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: isSel ? _dgreen : Colors.white.withValues(alpha: 0.08),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(p.numero, style: TextStyle(color: isSel ? Colors.white : Colors.white70, fontWeight: FontWeight.bold, fontSize: 13)),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(p.nom, style: TextStyle(color: isSel ? Colors.white : Colors.white70, fontWeight: FontWeight.w600, fontSize: 14)),
                      Row(children: [
                        Flexible(child: Text(rangLabel, style: TextStyle(color: rangColor, fontSize: 14), overflow: TextOverflow.ellipsis)),
                        if (p.driver.isNotEmpty) ...[
                          const Text(' · ', style: TextStyle(color: Colors.white24, fontSize: 14)),
                          Flexible(child: Text(p.driver, style: const TextStyle(color: Colors.white38, fontSize: 14), overflow: TextOverflow.ellipsis)),
                        ],
                      ]),
                    ],
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  decoration: BoxDecoration(
                    color: _scoreColor(p.scoreIA).withValues(alpha: 0.15),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: _scoreColor(p.scoreIA).withValues(alpha: 0.4)),
                  ),
                  child: Text('${p.scoreIA.round()}pts', style: TextStyle(color: _scoreColor(p.scoreIA), fontWeight: FontWeight.bold, fontSize: 14)),
                ),
                const SizedBox(width: 8),
                if (p.coteDecimale < 90)
                  Text('c.${p.cote}', style: const TextStyle(color: Colors.white38, fontSize: 14)),
                const SizedBox(width: 6),
                Icon(isSel ? Icons.check_circle : Icons.radio_button_unchecked, color: isSel ? _green : Colors.white24, size: 20),
              ]),
            ),
          );
        }),
      ],
    );
  }

  // ── Sélecteur de mise ────────────────────────────────────────────────────────

  /// ★ B1-T12 / LOT 2-B — Ouvre la SAISIE NUMÉRIQUE de la mise.
  ///
  /// Remplace le `Slider` supprimé. `showDialog` n'empile aucune route plein
  /// écran : au retour, la fiche de pari, son onglet et son défilement sont
  /// ceux d'avant l'ouverture.
  ///
  /// ENREGISTREMENT : la valeur n'est écrite dans `_mise` QU'À la validation.
  /// Une annulation ne peut donc pas modifier la mise précédente ; l'état
  /// « en cours de saisie » vit dans le contrôleur de la fenêtre, pas ici.
  ///
  /// Les montants rapides (2/5/10/20/50/100/200) restent en dessous et sont
  /// parfaitement compatibles : ils écrivent directement `_mise`.
  Future<void> _ouvrirSaisieMise() async {
    final saisie = await showDialog<double>(
      context: context,
      builder: (_) => MiseManuelleDialog(montantActuel: _mise),
    );
    // `null` = annulation : on ne touche À RIEN.
    if (saisie == null || !mounted) return;
    setState(() => _mise = saisie);
  }

  Widget _buildMiseSelector() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text('Montant de la mise', style: TextStyle(color: Colors.white70, fontSize: 14, fontWeight: FontWeight.w600)),
        const SizedBox(height: 10),
        // ★ B1-T12 / LOT 2-B — LE SLIDER EST SUPPRIMÉ.
        //
        //   Historique mesuré (voir rapport) : ce `Slider` datait du premier
        //   commit du dépôt (`ddde819`) et n'avait jamais été retiré ; la
        //   correction UX « saisie manuelle sans slider » (commit cd9f011,
        //   v10.36) avait été appliquée à `simulation_screen.dart` SEULEMENT.
        //   Il est ici remplacé par un champ numérique, sans en conserver la
        //   moindre trace dans ce parcours.
        //
        //   ⚠️ AUCUNE BORNE 2–200 € N'EST REPORTÉE. Le Slider imposait
        //   `min: 2, max: 200` par commodité d'interface, pas par règle
        //   métier : mesuré, aucune contrainte équivalente n'existe dans le
        //   modèle ni dans le provider (le seul seuil du projet est
        //   `montantMise > 0`, c.-à-d. « une mise strictement positive »).
        //
        //   Le montant est désormais SAISI : toucher le montant ouvre le
        //   clavier numérique (voir `_ouvrirSaisieMise`).
        GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: _ouvrirSaisieMise,
          child: Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 12),
            decoration: BoxDecoration(
              color: _card,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: _gold.withValues(alpha: 0.4)),
            ),
            child: Column(children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Flexible(
                    child: Text(
                      _miseAffichee,
                      style: const TextStyle(color: _gold, fontSize: 36, fontWeight: FontWeight.bold, letterSpacing: 1),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  const SizedBox(width: 8),
                  const Icon(Icons.edit, size: 18, color: Colors.white38),
                ],
              ),
              const SizedBox(height: 2),
              const Text(
                'Toucher pour saisir le montant',
                style: TextStyle(color: Colors.white38, fontSize: 11),
              ),
              const SizedBox(height: 6),
              Builder(builder: (_) {
                final tp = _typesPari[_typePariIndex];
                final isMulti = tp == 'Tiercé' || tp == 'Quarté+' || tp == 'Quinté+';
                final isCouple = tp == 'Couplé Gagnant' || tp == 'Couplé Placé';
                final isGP = tp == 'Gagnant+Placé';
                String sousTitre;
                if (isMulti) {
                  // Tiercé/Quarté+/Quinté+ : afficher ordre + désordre, pas la cote du cheval
                  final res = tp == 'Tiercé'
                      ? GainCalculator.tierce(_mise, _getCotes3(), _nbPartants)
                      : tp == 'Quarté+'
                          ? GainCalculator.quarte(_mise, _getCotes4(), _nbPartants)
                          : GainCalculator.quinte(_mise, _getCotes5(), _nbPartants);
                  // gainNet = gain en ordre (net), gainSiDesordre = gain désordre (net)
                  final retourOrdre    = res.gainNet + _mise;
                  final retourDesordre = (res.gainSiDesordre ?? 0) + _mise;
                  sousTitre = 'Ordre ~${fmtEuros(retourOrdre)} €  •  Désordre ~${fmtEuros(retourDesordre)} €';
                } else if (isCouple) {
                  sousTitre = 'Retour estimé : ~${fmtEuros(_retourTotal)} €  (≈×${_coteAffichee.toStringAsFixed(1)})';
                } else if (isGP) {
                  sousTitre = 'Retour billet : ~${fmtEuros(_retourTotal)} €  (2 composantes : 2 mises engagées)';
                } else {
                  // Simple Gagnant / Simple Placé : cote du cheval, cohérente
                  sousTitre = 'Retour billet : ~${fmtEuros(_retourTotal)} €  (cote ×${_coteAffichee.toStringAsFixed(1)})';
                }
                return Text(sousTitre, style: const TextStyle(color: Colors.white38, fontSize: 13));
              }),
            ]),
          ),
        ),
        const SizedBox(height: 10),
        Wrap(
          spacing: 8, runSpacing: 8,
          children: [2.0, 5.0, 10.0, 20.0, 50.0, 100.0, 200.0].map((v) {
            final sel = (_mise - v).abs() < 0.5;
            return GestureDetector(
              onTap: () => setState(() => _mise = v),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 120),
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                decoration: BoxDecoration(
                  color: sel ? _gold.withValues(alpha: 0.2) : _card,
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: sel ? _gold : Colors.white.withValues(alpha: 0.15), width: sel ? 1.5 : 1.0),
                ),
                child: Text('${v.toInt()} €', style: TextStyle(color: sel ? _gold : Colors.white60, fontWeight: sel ? FontWeight.bold : FontWeight.normal, fontSize: 13)),
              ),
            );
          }).toList(),
        ),
      ],
    );
  }

  // ── Aperçu du gain (récapitulatif honnête selon chaque type) ────────────────

  Widget _buildGainPreview() {
    if (_chevalSelectionne == null && !_sansPartants) return const SizedBox.shrink();
    final p = _chevalSelectionne;
    final typePari = _typesPari[_typePariIndex];
    final isGagnantPlace  = typePari == 'Gagnant+Placé';
    final isPlace         = typePari == 'Simple Placé';
    final isCouple        = typePari == 'Couplé Gagnant' || typePari == 'Couplé Placé';
    final isCoupleGagnant = typePari == 'Couplé Gagnant';
    final isCouplePlace   = typePari == 'Couplé Placé';
    final isMulti         = typePari == 'Tiercé' || typePari == 'Quarté+' || typePari == 'Quinté+';

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: _dgreen.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: _green.withValues(alpha: 0.3)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // ── En-tête
          LigneFluide(children: [
            const Text('Récapitulatif du pari',
                style: TextStyle(color: Colors.white70, fontSize: 13, fontWeight: FontWeight.w600)),
            const Spacer(),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
              decoration: BoxDecoration(
                color: _dgreen.withValues(alpha: 0.3),
                borderRadius: BorderRadius.circular(6),
              ),
              child: Text(typePari,
                  style: TextStyle(color: _green, fontSize: 11, fontWeight: FontWeight.bold)),
            ),
          ]),
          const SizedBox(height: 10),

          // ── Cheval(s) sélectionné(s)
          if (isCouple) ...[
            // Afficher les 2 chevaux du couplé
            ...() {
              final nums = _numerosFinaux.take(2).toList();
              final partants = widget.course.partants;
              return nums.map((numero) {
                final cheval = partants
                    .where((x) => int.tryParse(x.numero) == numero)
                    .firstOrNull;
                final nom = cheval?.nom ?? '?';
                return _summaryRow('🐎 Cheval', 'N°$numero — $nom');
              }).toList();
            }(),
          ] else if (p != null)
            _summaryRow('🐎 Cheval', 'N°${p.numero} — ${p.nom}'),

          // ── Mise (double si Gagnant+Placé)
          if (isGagnantPlace) ...[
            _summaryRow('💰 Mise engagée', '${fmtEuros(_mise)} × 2 = ${fmtEuros(_mise * 2)} €',
                highlight: true, color: const Color(0xFFFFB74D)),
            _summaryRow('  ↳ Gagnant', _miseAffichee),
            _summaryRow('  ↳ Placé',   _miseAffichee),
          ] else
            _summaryRow('💰 Mise', _miseAffichee),

          const SizedBox(height: 6),

          // ── Cote(s) selon le type
          if (isPlace) ...[
            _summaryRow('📊 Cote Gagnant (info)', '× ${_coteGagnant.toStringAsFixed(2)}',
                color: Colors.white38),
            _summaryRow('📊 Cote Placé (÷${_nbPartants >= 8 ? "4" : "3"})',
                '× ${_cotePlacee.toStringAsFixed(2)}', highlight: true),
          ] else if (isGagnantPlace) ...[
            _summaryRow('📊 Cote Gagnant', '× ${_coteGagnant.toStringAsFixed(2)}'),
            _summaryRow('📊 Cote Placé',   '× ${_cotePlacee.toStringAsFixed(2)}'),
          ] else if (isCoupleGagnant) ...[
            _summaryRow('📊 Cote estimée Couplé', '≈ ×${_getCoupleGagnantEstime().toStringAsFixed(1)}',
                highlight: true),
            _summaryRow('ℹ️ Top 2 dans n\'importe quel ordre', '',
                color: Colors.white38),
          ] else if (isCouplePlace) ...[
            _summaryRow('📊 Cote estimée Couplé Placé', '≈ ×${_getCouplePlaceEstime().toStringAsFixed(1)}',
                highlight: true),
            _summaryRow('ℹ️ Les 2 chevaux dans le top 3', '',
                color: Colors.white38),
          ] else if (!isMulti && !isCouple)
            _summaryRow('📊 Cote', '× ${_coteGagnant.toStringAsFixed(2)}'),

          const Divider(color: Colors.white12, height: 16),

          // ── Scénarios selon le type
          if (typePari == 'Simple Gagnant') ...[
            _scenarioRow('🏆 Si 1er', '${fmtEuros(_retourTotal)} €', Colors.greenAccent),
            _scenarioRow('❌ Si 2e+', '-$_miseAffichee', const Color(0xFFEF5350)),
          ] else if (isPlace) ...[
            _scenarioRow('🎯 Si top 3', '${fmtEuros(_retourTotal)} €', Colors.greenAccent),
            _scenarioRow('❌ Si 4e+',   '-$_miseAffichee', const Color(0xFFEF5350)),
          ] else if (isCoupleGagnant) ...[
            _scenarioRow('🏆 Si les 2 dans le top 2',
                '+${fmtEuros(_gainEstime)} €', Colors.greenAccent),
            _scenarioRow('🥈 Si 1 seul dans le top 2',
                '-$_miseAffichee (perdu)', const Color(0xFFEF5350)),
            _scenarioRow('❌ Aucun dans le top 2',
                '-$_miseAffichee', const Color(0xFFEF5350)),
          ] else if (isCouplePlace) ...[
            _scenarioRow('🏆 Si les 2 dans le top 3',
                '+${fmtEuros(_gainEstime)} €', Colors.greenAccent),
            _scenarioRow('❌ Si 1 seul dans le top 3',
                '-$_miseAffichee (perdu)', const Color(0xFFEF5350)),
          ] else if (isGagnantPlace) ...[
            // ★ SOUS-LOT B : on affiche le RETOUR BRUT (mise incluse) et le
            //   BÉNÉFICE NET séparément, calculés sur les DEUX composantes.
            //   L'ancienne ligne ajoutait deux fois le bénéfice au lieu du
            //   retour, et déduisait deux mises d'un gain qui n'en contenait
            //   qu'une.
            Builder(builder: (_) {
              final gagnant = calculerGain(composantes: [
                ComposanteMise(
                    mise: _mise, rapport: _coteGagnant > 1 ? _coteGagnant : null),
                ComposanteMise(
                    mise: _mise, rapport: _cotePlacee > 1 ? _cotePlacee : null),
              ]);
              final placeSeul = calculerGain(composantes: [
                ComposanteMise(mise: _mise, rapport: null),
                ComposanteMise(
                    mise: _mise, rapport: _cotePlacee > 1 ? _cotePlacee : null),
              ]);
              final retourG = gagnant.retourBrut;
              final netG = gagnant.beneficeNet;
              final netP = placeSeul.retourBrut != null
                  ? placeSeul.retourBrut! - 2 * _mise
                  : null;
              return Column(children: [
                _scenarioRow(
                    '🏆 Si 1er (Gagnant + Placé)',
                    retourG == null
                        ? 'Non calculable'
                        : '${fmtEuros(retourG)} € brut'
                            '${netG == null ? '' : ' / ${netG >= 0 ? '+' : ''}${fmtEuros(netG)} € net'}',
                    Colors.greenAccent),
                _scenarioRow(
                    '🥈 Si 2e/3e (Placé seul)',
                    netP == null
                        ? 'Non calculable'
                        : '${netP >= 0 ? '+' : ''}${fmtEuros(netP)} € net',
                    netP != null && netP >= 0
                        ? const Color(0xFFFFB74D)
                        : const Color(0xFFEF5350)),
                _scenarioRow('❌ Si 4e+', '-${(_mise * 2).toStringAsFixed(0)} €',
                    const Color(0xFFEF5350)),
              ]);
            }),
          ] else if (typePari == 'Tiercé') ...[
            () {
              final r = GainCalculator.tierce(_mise, _getCotes3(), _nbPartants);
              return Column(children: [
                _scenarioRow('🏆 Dans l\'ordre',   '+${fmtEuros(r.gainNet)} €', Colors.greenAccent),
                _scenarioRow('🥈 Dans le désordre','+${fmtEuros(r.gainSiDesordre ?? 0)} €', const Color(0xFFFFB74D)),
                _scenarioRow('❌ Perdu',            '-$_miseAffichee', const Color(0xFFEF5350)),
              ]);
            }(),
          ] else if (typePari == 'Quarté+') ...[
            () {
              final r = GainCalculator.quarte(_mise, _getCotes4(), _nbPartants);
              return Column(children: [
                _scenarioRow('🏆 Dans l\'ordre',   '+${fmtEuros(r.gainNet)} €', Colors.greenAccent),
                _scenarioRow('🥈 Dans le désordre','+${fmtEuros(r.gainSiDesordre ?? 0)} €', const Color(0xFFFFB74D)),
                _scenarioRow('❌ Perdu',            '-$_miseAffichee', const Color(0xFFEF5350)),
              ]);
            }(),
          ] else if (typePari == 'Quinté+') ...[
            () {
              final r = GainCalculator.quinte(_mise, _getCotes5(), _nbPartants);
              return Column(children: [
                _scenarioRow('🏆 Dans l\'ordre',   '+${fmtEuros(r.gainNet)} €', Colors.greenAccent),
                _scenarioRow('🥈 Dans le désordre','+${fmtEuros(r.gainSiDesordre ?? 0)} €', const Color(0xFFFFB74D)),
                _scenarioRow('⭐ Bonus 4/5 bons',  '+${fmtEuros(r.gainBonus4sur5 ?? 0)} €', const Color(0xFF64B5F6)),
                _scenarioRow('❌ Perdu',            '-$_miseAffichee', const Color(0xFFEF5350)),
              ]);
            }(),
          ],

          const SizedBox(height: 8),

          // ── Score IA
          if (p != null)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              decoration: BoxDecoration(
                color: _scoreColor(p.scoreIA).withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(8),
              ),
              child: LigneFluide(children: [
                Icon(Icons.psychology, color: _scoreColor(p.scoreIA), size: 14),
                const SizedBox(width: 6),
                Text('Score IA : ${p.scoreIA.round()}/100 — ${p.labelIA}',
                    style: TextStyle(color: _scoreColor(p.scoreIA),
                        fontSize: 14, fontWeight: FontWeight.w600)),
              ]),
            ),

          // ── Avertissement gains estimés pour les combis
          if (isMulti) ...[
            const SizedBox(height: 6),
            const Text(
              '⚠️ Gains estimés — le dividende réel est fixé par PMU après la course',
              style: TextStyle(color: Colors.white38, fontSize: 11),
            ),
          ],
        ],
      ),
    );
  }

  Widget _scenarioRow(String label, String valeur, Color color) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Expanded(child: Text(label, style: const TextStyle(color: Colors.white60, fontSize: 13))),
          Text(valeur, style: TextStyle(color: color, fontWeight: FontWeight.bold, fontSize: 14)),
        ],
      ),
    );
  }

  Widget _summaryRow(String label, String value, {bool highlight = false, Color? color}) {
    final valueColor = color ?? (highlight ? _gold : Colors.white);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Expanded(child: Text(label, style: const TextStyle(color: Colors.white54, fontSize: 13))),
          Text(value, style: TextStyle(
            color: valueColor,
            fontWeight: highlight ? FontWeight.bold : FontWeight.w500,
            fontSize: highlight ? 15 : 13,
          )),
        ],
      ),
    );
  }

  // ── Bouton Valider ───────────────────────────────────────────────────────────

  Widget _buildValiderBtn(BuildContext ctx) {
    final miseAffichee = _miseReelle;
    final typePariCurrent = _typesPari[_typePariIndex];
    final suffixeMise = typePariCurrent == 'Gagnant+Placé'
        ? '${fmtEuros(_mise)}×2=${fmtEuros(miseAffichee)} €'
        : '${fmtEuros(miseAffichee)} €';

    // Label adapté selon le type de pari
    final String label;
    if (_sansPartants) {
      label = 'Valider — $suffixeMise (Mise confirmée)';
    } else if (_estCouple) {
      final nums = _numerosFinaux.take(2).toList();
      final numsStr = nums.map((n) => 'N°$n').join(' + ');
      label = nums.length >= 2
          ? 'Valider — $suffixeMise — $numsStr'
          : 'Sélectionnez 2 chevaux pour le Couplé';
    } else if (_estPariCombi) {
      final nums = _numerosFinaux;
      label = nums.isNotEmpty
          ? 'Valider — $suffixeMise — ${nums.map((n) => "N°$n").join(" · ")}'
          : 'Valider — $suffixeMise';
    } else {
      label = 'Valider — $suffixeMise sur N°${_chevalSelectionne?.numero ?? "?"}';
    }

    return SizedBox(
      width: double.infinity,
      child: ElevatedButton.icon(
        icon: const Icon(Icons.check_circle, size: 20),
        label: Text(label, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15)),
        style: ElevatedButton.styleFrom(
          backgroundColor: _peutValider ? _dgreen : Colors.grey.shade800,
          foregroundColor: Colors.white,
          padding: const EdgeInsets.symmetric(vertical: 16),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
          elevation: _peutValider ? 3 : 0,
        ),
        onPressed: _peutValider ? () => _valider(ctx) : null,
      ),
    );
  }

  // ── Déjà suivi (bandeau informatif non bloquant) ────────────────────────────
  // ★ Fix écran gris v9.44 : ce widget n'est plus un remplacement du contenu.
  // Il s'affiche comme une bannière compacte AU-DESSUS des onglets, sans les masquer.

  Widget _buildDejasuiviBanner(BuildContext ctx) {
    return Container(
      margin: const EdgeInsets.fromLTRB(12, 4, 12, 4),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
      decoration: BoxDecoration(
        color: _gold.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: _gold.withValues(alpha: 0.35)),
      ),
      child: Row(
        children: [
          const Icon(Icons.bookmark, color: _gold, size: 18),
          const SizedBox(width: 8),
          const Expanded(
            child: Text(
              'Course déjà suivie — vous pouvez tout de même modifier votre pari.',
              style: TextStyle(color: _gold, fontSize: 12),
            ),
          ),
          TextButton(
            style: TextButton.styleFrom(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 0),
              minimumSize: Size.zero,
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            ),
            onPressed: () { Navigator.pop(ctx); widget.onBetPlaced(); },
            child: const Text('Mes Paris', style: TextStyle(color: _gold, fontSize: 12, fontWeight: FontWeight.bold)),
          ),
        ],
      ),
    );
  }

  // ── Header ──────────────────────────────────────────────────────────────────

  Widget _buildHeader() {
    final c = widget.course;
    final r = widget.reunion;
    return Container(
      padding: const EdgeInsets.fromLTRB(18, 8, 18, 14),
      decoration: BoxDecoration(
        color: _card,
        border: Border(bottom: BorderSide(color: Colors.white.withValues(alpha: 0.08))),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          LigneFluide(children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
              decoration: BoxDecoration(
                color: _dgreen.withValues(alpha: 0.25),
                borderRadius: BorderRadius.circular(6),
                border: Border.all(color: _green.withValues(alpha: 0.5)),
              ),
              child: Text('💰 Placer un pari', style: TextStyle(color: _green, fontSize: 14, fontWeight: FontWeight.bold)),
            ),
            const Spacer(),
            Text('${r.code} · C${c.numCourse}', style: const TextStyle(color: Colors.white38, fontSize: 14)),
          ]),
          const SizedBox(height: 8),
          Text(c.nom.isNotEmpty ? c.nom : 'Course ${c.numCourse}', style: const TextStyle(color: Colors.white, fontSize: 17, fontWeight: FontWeight.bold)),
          const SizedBox(height: 4),
          LigneFluide(children: [
            const Icon(Icons.location_on, color: Colors.white38, size: 13),
            const SizedBox(width: 3),
            Text(r.lieu, style: const TextStyle(color: Colors.white54, fontSize: 13)),
            const SizedBox(width: 12),
            const Icon(Icons.access_time, color: Colors.white38, size: 13),
            const SizedBox(width: 3),
            Text(c.heure, style: const TextStyle(color: Colors.white54, fontSize: 13)),
            const SizedBox(width: 12),
            // ★ BLOC 3 / LOT 2 — §2.4 : AFFICHAGE. Une seule unité garantie,
            //   que la source porte `'2100'` ou `'2100m'`. Le champ brut
            //   `c.distance` n'est pas modifié (il reste lu par les calculs
            //   et par la sérialisation).
            Text(c.distanceAffichee, style: const TextStyle(color: Colors.white38, fontSize: 14)),
            if (c.isQuinte) ...[
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                decoration: BoxDecoration(
                  color: _gold.withValues(alpha: 0.2),
                  borderRadius: BorderRadius.circular(4),
                  border: Border.all(color: _gold.withValues(alpha: 0.5)),
                ),
                child: const Text('QUINTÉ+', style: TextStyle(color: _gold, fontSize: 13, fontWeight: FontWeight.bold)),
              ),
            ],
          ]),
          const SizedBox(height: 8),
          Row(children: [
            TypePariBadge(
              type:      _typesPari[_typePariIndex],
              numeros:   _numerosFinaux.map((n) => n.toString()).toList(),
              nomFavori: _chevalSelectionne?.nom,
            ),
          ]),
        ],
      ),
    );
  }

  // ── Ouverture bookmaker ──────────────────────────────────────────────────────

  Future<void> _ouvrirBookmaker(BookmakerInfo bm, String? horseName) async {
    // Construire l'URL avec le cheval pré-rempli si possible
    String urlStr = bm.urlApp;

    // PMU : recherche spécifique hippisme
    if (bm.nom == 'PMU') {
      urlStr = 'https://www.pmu.fr/turf/offre/courses';
    }

    final url = Uri.parse(urlStr);
    if (await canLaunchUrl(url)) {
      await launchUrl(url, mode: LaunchMode.externalApplication);
    } else {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Impossible d\'ouvrir ${bm.nom}. Vérifiez votre connexion.'),
            backgroundColor: Colors.red.shade800,
          ),
        );
      }
    }
  }

  // ── Validation ───────────────────────────────────────────────────────────────

  void _valider(BuildContext ctx) {
    ZtPartant partant;

    if (_chevalSelectionne != null) {
      partant = _chevalSelectionne!;
    } else {
      // Pas de partants (grande course fictive)
      partant = ZtPartant(
        numero: '?', nom: 'Sélection IA', driver: '', musique: '',
        gains: '', record: '', cote: '', proprietaire: '', entraineur: '',
        ageSexe: '',
      );
    }

    final c = widget.course;
    final r = widget.reunion;

    // ── Identité OFFICIELLE de la course (A48) ───────────────────────────────
    // ★ MANDAT CORRECTIF A48 (§2) : `overrideKey` est la clé de STOCKAGE
    //   UNIQUE du ticket (elle porte l'horodatage de liaison, cf. B1-T12) ;
    //   elle n'est PAS une identité de course. L'ancien code, quand
    //   `overrideKey` était fourni, INVENTAIT une identité `(99, numCourse+1000)`
    //   et un `iaMemKey` valant `'${overrideKey}_ia'` : la mémoire IA recevait
    //   alors un pronostic rangé sous une réunion/course qui n'existe pas, et
    //   ce pronostic était relu par une clé contradictoire. L'identité est
    //   désormais TOUJOURS celle du programme : réunion + numéro de course
    //   réels, jamais dérivés de la clé de stockage.
    final int numR = _numReunion;
    final int numC = c.numCourse;

    // ── Construire la liste complète des numéros joués ──────────────────────
    final typePariLabel = _typesPari[_typePariIndex];
    final numPrincipal  = int.tryParse(partant.numero);

    // Utiliser le getter _numerosFinaux (manuel ou auto-IA)
    final numerosJoues = _numerosFinaux;

    // Résumé de la sélection pour le SnackBar
    final modeLabel = (_modeManuel && _estPariCombi) ? '✋ Manuel' : '🤖 IA auto';

    // ── Construire la clé mémoire IA (identique à celle du résultat) ────────
    // Format : R{numReunion}C{numCourse}_{JJ}{MM}{AAAA} — padding 0 pour cohérence
    //
    // ★ BLOC 3 / LOT 2 — MANDAT CORRECTIF (§3) : LA CLÉ MÉMOIRE IA PORTE LE JOUR
    //   DU PROGRAMME. C'est la MÊME identité que `_courseKey` du ticket et que
    //   la clé sous laquelle `IaMemoryService` enregistre le pronostic
    //   (`enregistrerPronostic` → `_dateReelleDeLaCourse` → `dateStr`). Avant,
    //   cette clé dérivait le jour de `heureDateTime` : pour une course de J
    //   partant à J+1, le pronostic était enregistré sous `…_28122026` alors
    //   que la course, son arrivée et le ticket portaient `…_27122026`.
    final jourProgramme = c.jourProgrammeJjmmaaaa;
    // ★ MANDAT CORRECTIF (4ᵉ passe) : LE REPLI SUR LE JOUR CIVIL DE
    //   `heureDateTime` EST SUPPRIMÉ. Il forgeait une clé mémoire
    //   (`…_28122026`) qui ne correspondait à AUCUN pronostic relu, puis
    //   l'ENREGISTRAIT sous cette identité erronée. Sans jour de programme
    //   établi, aucune clé n'est construite : `iaMemKey` reste `null`, la
    //   mémorisation du pronostic est SAUTÉE (l'état indéterminé est conservé,
    //   le ticket n'est pas privé de son identité — lui porte `jourProgramme`
    //   séparément).
    // ★ MANDAT CORRECTIF A48 (§2) : plus de clé `'${overrideKey}_ia'`.
    //   La clé mémoire IA est construite depuis la SEULE identité officielle
    //   (réunion + course réelles + jour du programme) par l'autorité
    //   centralisée `verifierCleMemoireIa` — identique à celle qui décide, en
    //   lecture et en écriture, dans `alert_service.dart`. `overrideKey` ne
    //   participe plus JAMAIS à l'identité mémoire.
    final String? iaMemKey =
        verifierCleMemoireIa(
      iaMemKey: null,
      numReunion: numR,
      numCourse: numC,
      jourProgramme: jourProgramme,
      ecriture: true,
    ).cle;

    // ── Enregistrer le pronostic IA avec les scores par critère ─────────────
    // C'est ici que l'IA « mémorise » ce qu'elle a prédit AVANT la course,
    // avec les valeurs détaillées de chaque critère pour permettre
    // l'apprentissage par gradient descent une fois le résultat connu.
    final partantsClasses = widget.course.partantsParRangIA;
    if (partantsClasses.isNotEmpty) {
      // ★ A53 (arbitrage) — LES CRITÈRES SONT EXTRAITS SUR LA COURSE FILTRÉE.
      //   `extraireScoresCriteres` recalculait sur `course.partants` ENTIER :
      //   un cheval disqualifié entrait dans le calcul des critères des autres.
      //   La liste officielle `widget.course` n'est pas modifiée.
      final scoresCriteres =
          IaPronosticEngine.extraireScoresCriteres(
              widget.course.courseAnalyseIA);

      // Calcul de la confiance : écart entre le 1er et le 2ème
      double confiancePredite = 65.0;
      if (partantsClasses.length >= 2) {
        final ecart = partantsClasses[0].scoreIA - partantsClasses[1].scoreIA;
        confiancePredite = (65.0 + ecart * 0.5).clamp(40.0, 95.0);
      }

      // Récupérer le type de pari IA conseillé au moment de la validation
      // (utilise _conseilIA qui calcule le type selon les scores actuels)
      final typePariPourIA = _conseilIA['label'] as String? ?? _typesPari[_typePariIndex];

      // ★ MANDAT CORRECTIF (4ᵉ passe) : sans identité démontrée, AUCUNE
      //   écriture en mémoire IA — l'état indéterminé est conservé tel quel.
      if (iaMemKey != null) {
        IaMemoryService.instance.enregistrerPronostic(
          courseKey: iaMemKey,
          course: widget.course,
          partantsClasses: partantsClasses,
          scoresCriteresMap: scoresCriteres,
          confiancePredite: confiancePredite,
          typePariConseille: typePariPourIA,
        );
      } else if (kDebugMode) {
        debugPrint('[BetBottomSheet] pronostic IA NON mémorisé '
            '(jour de programme non établi — aucune identité inventée)');
      }
    }

    // ══════════════════════════════════════════════════════════════════════
    //  ★ B1-T12 / ÉTAPE 1 — LIAISON CERTAINE DES DEUX TICKETS
    //
    //  PROBLÈME MESURÉ, AVANT CETTE CORRECTION
    //  Ce fichier crée DEUX objets pour UN pari :
    //    • un `TrackedCourse` (suivi + alertes), clé = `storageKey`, générée
    //      par `ajouterSuivi` sous la forme `<baseKey>_<millisecondes>` ;
    //    • un `UserPrediction` (profil + statistiques), id = `predId`,
    //      généré ici sous la forme `<baseKey>_<millisecondes>`.
    //  Les deux portent le MÊME format de base mais DEUX horodatages
    //  distincts, donc deux `millisecondsSinceEpoch` différents. Rien ne les
    //  reliait : les deux pipelines ignoraient mutuellement leur existence.
    //
    //  POURQUOI ON NE RÉPARE PAS ÇA PAR CORRESPONDANCE RÉUNION/COURSE
    //  Deux paris sur la même course produisent deux tickets qui ont
    //  exactement la même base `R1C6_ddmmyyyy`. Un rapprochement par cette
    //  base propagerait un gain au mauvais pari — formellement interdit.
    //
    //  SOLUTION RETENUE : les deux identifiants sont fabriqués ICI, à partir
    //  du MÊME horodatage, au moment où la correspondance est CERTAINE (on
    //  tient les deux objets dans la même portée). La `storageKey` est passée
    //  à `ajouterSuivi` via `overrideKey`, qui est le mécanisme PRÉVU pour
    //  une clé fournie par l'appelant (déjà utilisé par mes_paris_screen).
    //
    //  LIMITE ASSUMÉE : seuls les paris créés À PARTIR DE MAINTENANT sont
    //  liés. Un ticket historique reste `idTicketLie == null` — non lié, et
    //  on ne prétend pas le contraire. Aucune migration, aucune heuristique.
    //
    //  ★ COMPLÉMENT APRÈS MESURE — CE COMMENTAIRE DÉCRIVAIT UNE INTENTION QUI
    //  N'ÉTAIT QUE PARTIELLEMENT RÉALISÉE. `ajouterSuivi` ajoutait ENCORE son
    //  propre horodatage par-dessus `overrideKey`, si bien que la clé
    //  réellement persistée valait `<clé>_<ts2>` tandis que le pari de profil
    //  pointait sur `<clé>` : le lien retour était PENDANT (mesuré, corrigé
    //  dans `alert_service.ajouterSuivi`). Désormais l'identifiant est publié
    //  ICI, une seule fois, et les deux écritures le reçoivent tel quel.
    //
    //  UNICITÉ : c'est `genererIdentifiantTicket` qui la garantit (résolution
    //  microseconde + monotonie + vérification contre les deux magasins).
    //  Le widget n'invente plus d'horodatage, il DEMANDE un identifiant.
    // ══════════════════════════════════════════════════════════════════════
    final String predId = widget.alertService.genererIdentifiantTicket(
      _courseKey,
      idsProfil: ctx.read<PmuProvider>().predictions.map((p) => p.id).toSet(),
    );
    // La clé de suivi est EXACTEMENT le même identifiant : c'est ce qui rend
    // la liaison certaine dans LES DEUX SENS. Elle reste préfixée par la base
    // `R<n>C<n>_<ddmmyyyy>`, donc `estDejaEnSuivi` et la purge au chargement
    // continuent de fonctionner à l'identique.
    final String storageKeyLiee = predId;

    final estGP = typePariLabel == 'Gagnant+Placé';
    final tracked = TrackedCourse(
      numReunion: numR,
      numCourse: numC,
      nomCourse: c.nom.isNotEmpty ? c.nom : 'Course ${c.numCourse}',
      hippodrome: r.lieu,
      heureDepart: c.heureDateTime,
      // ★ BLOC 3 / LOT 2 — MANDAT CORRECTIF (§3) : le JOUR DU PROGRAMME est
      //   transmis au ticket, séparé de l'instant de départ (`heureDepart`).
      //   Sans cette ligne, `key` retomberait sur le jour civil du départ :
      //   une course du programme du 27/12 partant le 28/12 à 00h15 serait
      //   rangée sous `R1C3_28122026` et ne rejoindrait ni le programme, ni
      //   l'arrivée officielle, ni le pronostic IA (tous en `_27122026`).
      jourProgramme: c.jourProgrammeJjmmaaaa,
      nomCheval: partant.nom.isNotEmpty ? partant.nom : 'Favori IA',
      numeroCheval: numPrincipal,
      miseEngagee: _mise,
      typePari: typePariLabel,
      numerosJoues: numerosJoues,
      iaMemKey: iaMemKey,   // ← lien vers le pronostic IA mémorisé
      scoreIA: _chevalSelectionne?.scoreIA ?? 0.0,
      cote: _coteAffichee > 0 ? _coteAffichee : (_chevalSelectionne?.coteDecimale ?? 0.0),   // ← cote du TYPE DE PARI (Tiercé, Quinté...) pas la cote brute du cheval
      // ★ SOUS-LOT B : les mises et cotes des DEUX composantes d'un
      //   « Gagnant+Placé » sont enregistrées ici. Sans ces quatre champs, le
      //   ticket créé par ce chemin n'engageait qu'UNE mise de 10 € alors que
      //   l'utilisateur en paie DEUX, et aucun rapport par composante
      //   n'était conservé. Autres paris : null (comportement inchangé).
      miseGagnant: estGP ? _mise : null,
      misePlace: estGP ? _mise : null,
      coteGagnant: estGP && _coteGagnant > 1 ? _coteGagnant : null,
      cotePlace: estGP && _cotePlacee > 1 ? _cotePlacee : null,
      // ★ ÉTAPE 4-F + R13 — capture du pari RÉELLEMENT joué.
      //   • `codePmuOfficiel` : code du type sélectionné, via le référentiel.
      //   • `varianteChoisie` : TOUJOURS `null`. Le parieur ne choisit pas sa
      //     variante de rapport — c'est l'arrivée officielle qui décide s'il
      //     obtient Ordre, Désordre ou un Bonus (guide PMU). Écrire 'ordre'
      //     serait inventer une décision qu'il n'a jamais prise.
      //   • `numerosDansOrdre` : renseigné par [_numerosDansOrdreCapture] dès
      //     que le type impose un ordre à la saisie (Tiercé, Quarté+,
      //     Quinté+ — mesuré via `exigeOrdreExactSaisie`) ET que le parieur a
      //     ordonné exactement les chevaux joués. `null` sinon : on ne
      //     présente jamais un tri arbitraire comme une prédiction.
      //   • `formulePari` : `null`, Multi/Mini Multi n'étant pas proposés ici.
      codePmuOfficiel: _codePmuDuTypeChoisi,
      varianteChoisie: _varianteChoisiePourCapture,
      numerosDansOrdre: _numerosDansOrdreCapture,
      formulePari: null,
      // ★ B1-T12 / étape 1 — la liaison, écrite à la CRÉATION.
      //   Le suivi pointe vers l'id du pari de profil, qui est fabriqué plus
      //   bas avec le MÊME horodatage. Correspondance certaine, pas déduite.
      idTicketLie: predId,
    );

    // `overrideKey` = clé fournie par l'appelant. On l'utilise pour que la
    // storageKey réelle soit EXACTEMENT celle qu'on vient de fabriquer, au
    // lieu de laisser `ajouterSuivi` en générer une seconde (horodatage
    // différent = liaison perdue).
    widget.alertService
        .ajouterSuivi(tracked, overrideKey: storageKeyLiee);

    // ── Enregistrer le pari dans le profil utilisateur (PmuProvider) ─────────
    // C'est ce qui alimente les statistiques du tableau de bord.
    try {
      // ★ BLOC 3 / LOT 2 — MANDAT CORRECTIF (§3) : `UserPrediction.dateStr` est
      //   l'AUTORITÉ D'IDENTITÉ du pari (c'est elle que compare `memeQue` lors
      //   du rapprochement des résultats). Elle porte donc le JOUR DU PROGRAMME,
      //   comme la clé du ticket et la clé mémoire IA — jamais le jour civil de
      //   l'instant de départ. Repli : calcul historique, si le jour du
      //   programme n'est pas établi.
      //   ★ MANDAT CORRECTIF (4ᵉ passe) : LE REPLI SUR LE JOUR CIVIL DE
      //   `heureDateTime` EST SUPPRIMÉ ICI AUSSI. `UserPrediction.dateStr`
      //   étant l'AUTORITÉ D'IDENTITÉ du pari, la remplir avec l'instant de
      //   départ forgeait une identité (28/12 pour une course du programme du
      //   27/12 partie le 28/12 à 00h15) que `memeQue` opposait ensuite à juste
      //   titre. Sans jour du programme établi, la prédiction N'EST PAS ÉCRITE :
      //   l'état indéterminé est conservé tel quel — aucune identité inventée.
      final jp = c.jourProgrammeJjmmaaaa;
      if (jp == null) {
        if (kDebugMode) {
          debugPrint('[BetBottomSheet] pari NON écrit dans le profil '
              '(jour de programme non établi — aucune identité inventée)');
        }
        return;
      }
      final dateStr =
          '${jp.substring(4, 8)}-${jp.substring(2, 4)}-${jp.substring(0, 2)}';

      // Identifiant unique : courseKey + timestamp pour éviter les doublons
      // ★ B1-T12 : `predId` est désormais fabriqué PLUS HAUT, avec le même
      //   horodatage que la `storageKey` du suivi — c'est ce qui rend la
      //   liaison certaine. Aucune seconde génération ici, sinon les deux
      //   identifiants divergeraient à nouveau.

      // Numéro principal du cheval (ou 0 pour paris combinés sans cheval unique)
      final numChevalPred = numPrincipal ?? 0;

      // Cote utilisée selon le type de pari
      final coteForPred = _coteAffichee;

      // Score IA du cheval sélectionné (ou 0 si non dispo)
      final scoreIAForPred = _chevalSelectionne?.scoreIA ?? 0.0;

      // ★ B2-A : un Gagnant+Placé engage DEUX mises distinctes.
      //   10 € saisis = 10 € Gagnant + 10 € Placé = 20 € engagés.
      //   La mise saisie n'est JAMAIS divisée par deux.
      //   coteGagnant = cote de marché pré-course (coteDecimale du partant)
      //   cotePlace   = estimation arithmétique pré-course (_cotePlacee)
      //   Ce ne sont pas des rapports officiels PMU (ceux-ci n'arrivent
      //   qu'après la course via `rapports-definitifs`).
      //   Pour les autres types de paris : les 4 champs restent null.
      final bool estGagnantPlace = estTypeGagnantPlace(typePariLabel);

      final prediction = UserPrediction(
        id: predId,
        dateStr: dateStr,
        numReunion: numR,
        numCourse: numC,
        nomCourse: c.nom.isNotEmpty ? c.nom : 'Course ${c.numCourse}',
        hippodrome: r.lieu,
        numeroCheval: numChevalPred,
        nomCheval: partant.nom.isNotEmpty ? partant.nom : 'Favori IA',
        cote: coteForPred > 0 ? coteForPred : 2.5,
        typePari: typePariLabel,
        createdAt: DateTime.now(),
        isCorrect: null,
        scoreIA: scoreIAForPred,
        montantMise: _mise,
        gainRealise: null,
        // Numéros joués (essentiels pour retrouver le bon dividende PMU post-course)
        numerosJoues: numerosJoues,
        dividendePmuReel: null,
        combinaisonPmu: null,
        // ★ B2-A : ventilation Gagnant / Placé (uniquement pour Gagnant+Placé)
        miseGagnant: estGagnantPlace ? _mise : null,
        misePlace: estGagnantPlace ? _mise : null,
        coteGagnant: estGagnantPlace ? _coteGagnant : null,
        cotePlace: estGagnantPlace ? _cotePlacee : null,
        // ★ ÉTAPE 4-F (2/5) : même capture pour le ticket de profil
        //   utilisateur. Les deux points de création de ce fichier doivent
        //   porter exactement les mêmes valeurs, sinon le suivi et le profil
        //   décriraient deux paris différents.
        codePmuOfficiel: _codePmuDuTypeChoisi,
        varianteChoisie: _varianteChoisiePourCapture,
        numerosDansOrdre: _numerosDansOrdreCapture,
        formulePari: null,
        // ★ B1-T12 / étape 1 — la liaison, symétrique de celle du suivi.
        //   Le profil pointe vers la `storageKey` du `TrackedCourse`.
        idTicketLie: storageKeyLiee,
      );

      // ignore: use_build_context_synchronously
      if (ctx.mounted) {
        ctx.read<PmuProvider>().addPrediction(prediction);
      }
      // ★ v9.4 : stopper les alertes favori dès qu'un pari est placé sur cette course
      widget.alertService.marquerFavoriCommeParI(numR, numC);
    } catch (e) {
      // Ne pas bloquer si la sauvegarde échoue
      if (kDebugMode) debugPrint('Erreur sauvegarde UserPrediction: $e');
      // ★ B1-T12 / étape 1 (complément) — DÉFAILLANCE ENTRE LES DEUX ÉCRITURES.
      //
      //  Le suivi est déjà enregistré, le profil ne l'est pas. Il NE FAUT PAS
      //  laisser une liaison pendante qui prétendrait le contraire :
      //   • on libère l'identifiant réservé (sinon la réserve grossirait à
      //     chaque échec, sans jamais rien désigner) ;
      //   • et on EFFACE la liaison du suivi, pour que le ticket restant soit
      //     explicitement NON LIÉ plutôt que faussement lié.
      //  Aucune association erronée n'est donc possible : soit les deux
      //  pointent l'un vers l'autre, soit `idTicketLie` est `null` des deux
      //  côtés, ce qui est une information honnête et non un mensonge.
      widget.alertService.libererIdentifiantTicket(predId);
      widget.alertService.delierSuivi(storageKeyLiee);
    }

    Navigator.pop(ctx);

    // Message adapté selon simple ou combiné
    final msgPari = _estPariCombi
        ? '✅ $typePariLabel ($modeLabel) — ${numerosJoues.map((n) => "N°$n").join(" · ")} — $_miseAffichee'
        : '✅ Pari placé : $_miseAffichee sur N°${partant.numero} — ${partant.nom}';

    ScaffoldMessenger.of(ctx).showSnackBar(
      SnackBar(
        content: Row(children: [
          const Icon(Icons.check_circle, color: Colors.white, size: 18),
          const SizedBox(width: 10),
          Expanded(
            child: Text(msgPari, style: const TextStyle(fontSize: 13)),
          ),
        ]),
        backgroundColor: const Color(0xFF1B5E20),
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        duration: const Duration(seconds: 4),
        action: SnackBarAction(label: 'Voir', textColor: _gold, onPressed: widget.onBetPlaced),
      ),
    );

    widget.onBetPlaced();
  }
}
