// ═══════════════════════════════════════════════════════════════════════════
//  ÉPREUVE E8 — « ABSENCE DE DÉRIVE » (séries temporelles, détection de rupture)
//  Ligne de checklist 4.4 · Bloc 1 · chantier 56
//
//  Contrat d'origine (`PLAN_TECHNIQUE_REALISATION_CHANTIER56.md` §IX.2, B1-E8) :
//      « Absence de dérive — séries temporelles, détection de rupture »
//
//  ⚠️ AUCUNE CONSTANTE PROTÉGÉE N'EST RECOPIÉE DANS CE FICHIER.
//     Les 19 poids, la table de référence, la fenêtre et le facteur d'échelle du
//     graphe sont LUS dans la production ou DÉDUITS de mesures. Un test qui
//     recopie une constante ne prouve que son accord avec lui-même : il
//     resterait vert si la production changeait.
//
//  ⚠️ CHAQUE CONTRÔLE A UNE CONTRE-ÉPREUVE DISCRIMINANTE.
//     Un contrôle qui refuse TOUJOURS passe toutes les contre-épreuves
//     négatives sans rien valider. Chaque test « négatif » est donc doublé d'un
//     témoin positif qui doit réussir avec la MÊME assertion.
//
//  ⚠️ CE QUE CE FICHIER PROUVE, ET CE QU'IL NE PROUVE PAS.
//     • Il prouve ce que l'écran de diagnostic AFFICHE réellement, en montant
//       le widget de PRODUCTION (`IaTabMethodologie`) sur un journal seedé dans
//       `SharedPreferences` et relu par le service de production.
//     • Il NE prouve PAS que l'IA apprend bien, ni qu'un poids est « le bon ».
//     • Il NE prouve PAS qu'aucune dérive n'existe dans l'application : il
//       mesure la dérive TELLE QUE L'ÉCRAN LA CALCULE, et qualifie exactement
//       ce que cet indicateur mesure.
//     • Les vérifications sur appareil Android réel restent OBLIGATOIRES et ne
//       sont pas revendiquées ici.
//
//  ⚠️ AUCUNE MODIFICATION DE PRODUCTION. Poids, formules, seuils, gradient,
//     projection et mécanismes transactionnels sont intacts.
// ═══════════════════════════════════════════════════════════════════════════
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:pronostic_hippique/services/ia_memory_models.dart';
import 'package:pronostic_hippique/services/ia_memory_service.dart';
import 'package:pronostic_hippique/widgets/ia/ia_tab_methodologie.dart';

// ───────────────────────────────────────────────────────────────────────────
//  Semis du journal — format EXACT relu par `JournalEntree.fromJson`
// ───────────────────────────────────────────────────────────────────────────

/// Jour de référence déterministe : aucune date du jour réel n'entre ici.
final DateTime _origine = DateTime(2026, 10, 1, 10);

Map<String, dynamic> _entree(
  String date,
  Map<String, double> apres, {
  String methode = 'gradient',
}) =>
    <String, dynamic>{
      'date': date,
      'nomCourse': 'course $date',
      'discipline': 'economie',
      'nbCoursesAnalysees': 1,
      'diagnostic': 'entrée de test',
      'avant': apres,
      'apres': apres,
      'scorePerf': 0.0,
      'methode': methode,
    };

/// Une entrée pour le `jour`-ième jour (0-based) après l'origine.
Map<String, dynamic> _entreeJour(
  int jour,
  Map<String, double> apres, {
  String methode = 'gradient',
  int heure = 0,
}) =>
    _entree(
      _origine.add(Duration(days: jour, hours: heure)).toIso8601String(),
      apres,
      methode: methode,
    );

/// Les poids d'usine, tels que la production les produit au démarrage.
Map<String, double> _usine() => IaPoidsAdaptatifs.effectif().versMap();

/// Copie des poids d'usine dont UN SEUL critère est remplacé.
Map<String, double> _usineAvec(String cle, double valeur) =>
    Map<String, double>.from(_usine())..[cle] = valeur;

Future<void> _semer(List<Map<String, dynamic>> journal) async {
  SharedPreferences.setMockInitialValues(<String, Object>{
    'ia_journal_v2': journal.map((e) => json.encode(e)).toList(),
  });
  await IaMemoryService.instance.recharger();
}

// ───────────────────────────────────────────────────────────────────────────
//  Montage du widget de PRODUCTION
// ───────────────────────────────────────────────────────────────────────────
Future<void> _monter(WidgetTester tester) async {
  // Écran haut : le `ListView` de production rend alors TOUS ses enfants, ce
  // qui rend les barres du graphe dénombrables. Sans cela, la paresse du
  // viewport masquerait des barres existantes et « 0 barre » serait vrai par
  // artefact de rendu, pas par filtrage.
  tester.view.physicalSize = const Size(1200, 6000);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(const MaterialApp(
    home: Scaffold(body: IaTabMethodologie()),
  ));
  await tester.pumpAndSettle();
}

/// Hauteurs des barres du graphe, dans l'ordre de construction.
List<double> _hauteurs() => find
    .byType(FractionallySizedBox)
    .evaluate()
    .map((e) => (e.widget as FractionallySizedBox).heightFactor)
    .whereType<double>()
    .toList();

// ═══════════════════════════════════════════════════════════════════════════
//  ★ LOT 22/12/2026 — LECTURE PAR CRITÈRE, PLUS PAR POSITION ABSOLUE.
//
//  L'écran n'affiche pas UNE série : il affiche les 3 critères les plus
//  écartés de `defauts`, chacun avec une série de barres. `_hauteurs()` rend
//  donc 3 × N barres, et l'ORDRE DES GROUPES dépend du tri de production
//  `|poids - defauts|` — qui a changé depuis que les poids initiaux passent
//  par la projection V6 (mesuré : `[cote, forme, gains]`, alors que
//  `defauts['forme'] = 0.25` reste la plus grande valeur du référentiel).
//
//  Lire `b[0..2]` supposait implicitement que le premier groupe était `forme` :
//  le test mesurait alors la série de `cote`, toutes barres au plancher du
//  clamp (0.3380281690140845), et concluait à tort à une « saturation ».
//  La cause n'était PAS l'affichage mais cette hypothèse de position.
//
//  Les séries sont donc désormais IDENTIFIÉES par le libellé de leur critère,
//  tel que l'écran l'écrit (`init: NN%  →  actuel: X%`). Aucune valeur n'est
//  recopiée : le libellé est construit depuis `defauts` de production.
// ═══════════════════════════════════════════════════════════════════════════

/// Séries du graphe, indexées par le libellé du critère, dans l'ordre de
/// construction. Parcours en profondeur (ordre du document) : chaque
/// `init: …` ouvre une série, chaque `FractionallySizedBox` l'alimente.
Map<String, List<double>> _seriesParCritere() {
  final Map<String, List<double>> out = <String, List<double>>{};
  String? cle;
  int compteur = 0;
  for (final Element e in find
      .byElementPredicate((Element el) =>
          el.widget is Text || el.widget is FractionallySizedBox)
      .evaluate()) {
    final Widget w = e.widget;
    if (w is Text) {
      final String? d = w.data;
      if (d != null && d.startsWith('init: ')) {
        cle = '#${compteur++}|$d';
        out[cle] = <double>[];
      }
    } else if (w is FractionallySizedBox) {
      final double? f = w.heightFactor;
      if (cle != null && f != null) out[cle]!.add(f);
    }
  }
  return out;
}

/// Série du critère `critere`, retrouvée par son libellé de production.
///
/// Échoue si le critère n'est pas suivi, ou si plusieurs séries portaient ce
/// libellé (ambiguïté) — auquel cas le test ne doit pas deviner.
List<double> _serieDe(String critere) {
  final double d = IaPoidsAdaptatifs.defauts[critere]!;
  final String attendu = 'init: ${(d * 100).toStringAsFixed(0)}%';
  final Map<String, List<double>> toutes = _seriesParCritere();
  final List<MapEntry<String, List<double>>> trouvees =
      toutes.entries.where((e) => e.key.contains(attendu)).toList();
  expect(trouvees.length, 1,
      reason: '★ E8 : le critère `$critere` doit être suivi UNE fois '
          '(libellé « $attendu »), mesuré ${trouvees.length} série(s) pour les '
          'libellés ${toutes.keys.toList()}');
  return trouvees.single.value;
}

/// Libellés de jour affichés sous les barres (`jj`).
List<String> _jours() => _textes()
    .where((t) => RegExp(r'^\d{2}$').hasMatch(t))
    .toList();

Iterable<String> _textes() => find
    .byType(Text)
    .evaluate()
    .map((e) => (e.widget as Text).data)
    .whereType<String>();

/// La ligne « Derive totale vs valeurs initiales : N pts » → N, ou `null`.
double? _deriveAffichee() {
  for (final t in _textes()) {
    final m = RegExp(r'Derive totale vs valeurs initiales\s*:\s*([0-9.]+)\s*pts')
        .firstMatch(t);
    if (m != null) return double.parse(m.group(1)!);
  }
  return null;
}

/// Le libellé de diagnostic de convergence, ou `null`.
String? _diagnostic() {
  for (final t in _textes()) {
    if (t.contains('Aucun apprentissage') ||
        t.contains('quasi-inchang') ||
        t.contains('Convergence mod') ||
        t.contains('Convergence forte')) {
      return t;
    }
  }
  return null;
}

void main() {
  // ═══════════════════════════════════════════════════════════════════════
  //  E8-a — CE QUE L'INDICATEUR MESURE EXACTEMENT
  //
  //  L'écran compare les poids courants à `defauts`. Ce test mesure cette
  //  comparaison sur un état VIERGE (aucun apprentissage), sans recopier une
  //  seule valeur. Le résultat n'est pas un jugement : c'est la définition de
  //  l'indicateur, indispensable pour interpréter E8-b et E8-b-bis.
  // ═══════════════════════════════════════════════════════════════════════
  test('E8-a — état d\'usine : l\'indicateur compare à `defauts`, pas à zéro',
      () {
    final usine = IaPoidsAdaptatifs.effectif();

    // (1) Aucun apprentissage n'a eu lieu.
    expect(usine.nbMisesAJour, 0,
        reason: '★ E8-a : un état d\'usine ne porte aucun apprentissage');

    final cles = IaPoidsAdaptatifs.defauts.keys.toList();
    expect(cles.length, 19, reason: '★ E8-a : la table de référence a 19 clés');

    // (2) Dérive calculée EXACTEMENT comme l'écran la calcule.
    var derive = 0.0;
    final ecarts = <String, double>{};
    for (final c in cles) {
      final d = (usine.getPoids(c) - IaPoidsAdaptatifs.defauts[c]!).abs();
      ecarts[c] = d;
      derive += d;
    }

    // (3) La projection d'usine n'est PAS l'identité : tous les critères bougent.
    final bouges = ecarts.entries.where((e) => e.value > 1e-12).length;
    expect(bouges, 19,
        reason: '★ E8-a : l\'état d\'usine passe par la projection ; mesuré '
            '$bouges/19 critères déplacés par rapport à `defauts`');

    // (4) La somme d'usine est un budget propre, celle de `defauts` non.
    final sommeUsine = IaPoidsAdaptatifs.kClesOrdonnees
        .fold<double>(0, (s, k) => s + usine.getPoids(k));
    final sommeDefauts =
        IaPoidsAdaptatifs.defauts.values.fold<double>(0, (s, v) => s + v);
    expect((sommeUsine - 1.0).abs(), lessThan(1e-9),
        reason: '★ E8-a : somme des poids d\'usine = $sommeUsine');
    expect((sommeDefauts - sommeUsine).abs(), greaterThan(0.2),
        reason: '★ E8-a : `defauts` et l\'état d\'usine ont des sommes '
            'DIFFÉRENTES ($sommeDefauts vs $sommeUsine) — cause de l\'écart '
            'affiché à vide, voir E8-b');

    // (5) CONSÉQUENCE, énoncée sans la maquiller : sur un état vierge, la
    //     dérive calculée est déjà notable. Ce n'est pas une dérive
    //     d'apprentissage, c'est l'écart au REPÈRE d'affichage.
    expect(derive, greaterThan(0.2),
        reason: '★ E8-a : dérive sur état d\'usine = $derive — décomposée : '
            '${ecarts.entries.map((e) => '${e.key}='
                '${e.value.toStringAsFixed(6)}').join(', ')}');

    // Mesures publiées : elles doivent figurer dans le rapport de clôture.
    // ignore: avoid_print
    print('  [E8-a] somme usine = ${sommeUsine.toStringAsFixed(12)} / '
        'somme defauts = ${sommeDefauts.toStringAsFixed(12)}');
    // ignore: avoid_print
    print('  [E8-a] criteres deplaces par la projection : $bouges/19');
    // ignore: avoid_print
    print('  [E8-a] deriveTotal(usine vs defauts) = ${derive.toStringAsFixed(6)}');
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  E8-b — DE QUOI DÉPEND RÉELLEMENT L'INDICATEUR DE DÉRIVE
  //
  //  L'écran porte DEUX objets distincts qu'il ne faut pas confondre :
  //    • la DÉRIVE + le DIAGNOSTIC, calculés sur les poids COURANTS ;
  //    • la SÉRIE (barres, jours), calculée sur le JOURNAL.
  //
  //  Ce test mesure la dépendance de la dérive, par DEUX contre-épreuves
  //  opposées et avec la MÊME assertion :
  //    (B) changer le BLOB de poids change la dérive   → l'indicateur répond ;
  //    (A) changer le JOURNAL ne la change pas          → l'indicateur ne
  //        confond pas série et état courant.
  //  Sans (B), « la dérive vaut 26 pts » serait compatible avec un affichage
  //  figé ; sans (A), on croirait à tort que le graphique pilote le diagnostic.
  // ═══════════════════════════════════════════════════════════════════════
  testWidgets('E8-b — état vierge : diagnostic neutralisé, dérive non nulle ; '
      'et la dérive suit le BLOB de poids, pas le JOURNAL', (tester) async {
    // (1) État vierge : aucun journal, aucun blob de poids.
    await _semer(const <Map<String, dynamic>>[]);
    await _monter(tester);

    final derive = _deriveAffichee();
    final diag = _diagnostic();
    expect(derive, isNotNull,
        reason: '★ E8-b : la ligne de dérive doit être affichée');
    expect(diag, contains('Aucun apprentissage'),
        reason: '★ E8-b : sans apprentissage, le diagnostic doit le DIRE '
            '(mesuré « $diag »)');
    expect(derive!, greaterThan(20.0),
        reason: '★ E8-b : dérive affichée à vide = $derive pts alors que '
            '`nbMisesAJour == 0`. L\'indicateur ne mesure donc PAS la dérive '
            'd\'APPRENTISSAGE : il mesure l\'écart au repère `defauts`.');

    // (A) Contre-épreuve NÉGATIVE : un journal dont les points ramènent un
    //     critère exactement sur sa valeur d'init ne change PAS la dérive,
    //     parce que la dérive lit les poids COURANTS, pas le journal.
    const critere = 'forme';
    final retourAuRepere =
        _usineAvec(critere, IaPoidsAdaptatifs.defauts[critere]!);
    await _semer(<Map<String, dynamic>>[
      _entreeJour(0, retourAuRepere),
      _entreeJour(1, retourAuRepere),
      _entreeJour(2, retourAuRepere),
    ]);
    await _monter(tester);

    final deriveApresJournal = _deriveAffichee();
    expect(deriveApresJournal, isNotNull);
    expect(deriveApresJournal!, equals(derive),
        reason: '★ E8-b : MESURÉ — le JOURNAL ne pilote pas la dérive '
            '($derive → $deriveApresJournal). Il ne pilote que la SÉRIE. '
            'Confondre les deux ferait conclure à tort que le graphique '
            'alimente le diagnostic.');

    // (B) Contre-épreuve POSITIVE : en écrivant le BLOB de poids avec des
    //     poids EXACTEMENT égaux au repère, la dérive doit tomber à zéro et
    //     le diagnostic changer. C'est ce qui prouve que l'indicateur répond.
    SharedPreferences.setMockInitialValues(<String, Object>{
      'ia_poids_v3': json.encode(IaPoidsAdaptatifs.fromJson(
        <String, dynamic>{
          ...IaPoidsAdaptatifs.defauts,
          'nbMisesAJour': 40,
        },
      ).toJson()),
      'ia_journal_v2': <String>[],
    });
    await IaMemoryService.instance.recharger();
    await _monter(tester);

    final deriveAuRepere = _deriveAffichee();
    final diagAuRepere = _diagnostic();
    expect(deriveAuRepere, isNotNull);
    expect(deriveAuRepere!, lessThan(1.0),
        reason: '★ E8-b : des poids EXACTEMENT au repère doivent donner une '
            'dérive quasi nulle (mesuré $deriveAuRepere pts) — l\'indicateur '
            'répond donc bien aux poids');
    expect(diagAuRepere, isNot(equals(diag)),
        reason: '★ E8-b : et le diagnostic doit changer (mesuré '
            '« $diagAuRepere » vs « $diag »)');

    // ignore: avoid_print
    print('  [E8-b] derive affichee : vierge = ${derive} pts | '
        'apres journal = ${deriveApresJournal} pts | '
        'poids au repere = ${deriveAuRepere} pts');
    // ignore: avoid_print
    print('  [E8-b] diagnostic : vierge = « $diag » | au repere = « $diagAuRepere »');
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  E8-c — LA FENÊTRE EST BORNÉE, SANS ÊTRE AVIDE
  //
  //  Contrôle : au-delà d'une taille de fenêtre, le nombre de jours affichés
  //  sature. Contre-épreuve : en deçà, tous les jours sont affichés.
  //  Aucune valeur de fenêtre n'est écrite ici : elle est DÉDUITE des mesures.
  // ═══════════════════════════════════════════════════════════════════════
  testWidgets('E8-c — fenêtre bornée au-delà d\'un seuil, exhaustive en deçà',
      (tester) async {
    final apres = _usine();

    /// Nombre de JOURS distincts affichés pour `n` jours journalisés.
    /// Les libellés se répètent une fois par critère suivi ; le nombre de
    /// critères suivi est déduit de la mesure à 3 jours (aucun troncage
    /// possible), puis réutilisé.
    late int facteur;

    Future<int> joursAffiches(int n) async {
      await _semer(<Map<String, dynamic>>[
        for (var i = 0; i < n; i++) _entreeJour(i, apres),
      ]);
      await _monter(tester);
      final total = _jours().length;
      if (n == 3) {
        expect(total % 3, 0,
            reason: '★ E8-c : à 3 jours, les libellés sont un multiple de 3 '
                '(mesuré $total)');
        facteur = total ~/ 3;
        expect(facteur, greaterThan(0),
            reason: '★ E8-c : au moins un critère suivi');
        return 3;
      }
      expect(total % facteur, 0,
          reason: '★ E8-c : à $n jours, les libellés restent un multiple du '
              'nombre de critères suivis ($facteur), mesuré $total');
      return total ~/ facteur;
    }

    final j3 = await joursAffiches(3);
    final j20 = await joursAffiches(20);
    final j35 = await joursAffiches(35);

    expect(j3, 3,
        reason: '★ E8-c : 3 jours journalisés ⇒ 3 jours affichés (mesuré $j3) '
            '— la fenêtre ne tronque pas en deçà');
    expect(j20, lessThan(20),
        reason: '★ E8-c : la fenêtre est réellement bornée (20 jours → $j20) '
            '⇒ valeur de fenêtre mesurée = $j20');
    expect(j35, j20,
        reason: '★ E8-c : au-delà du seuil, saturation (35 jours → $j35, '
            '20 jours → $j20)');
    expect(j20, greaterThan(0),
        reason: '★ E8-c : la fenêtre n\'est pas vide');

    // ignore: avoid_print
    print('  [E8-c] jours journalises -> jours affiches : '
        '3 -> $j3 | 20 -> $j20 | 35 -> $j35  '
        '(fenetre mesuree = $j20, criteres suivis = $facteur)');

    // La fenêtre conserve les jours les PLUS RÉCENTS.
    // ⚠️ Le dernier JOUR est le dernier LIBELLÉ de l'écran (le graphe construit
    //    ses critères l'un après l'autre, chacun avec la série complète).
    final dernier = _jours().last;
    final attendu = _origine
        .add(Duration(days: 34))
        .day
        .toString()
        .padLeft(2, '0');
    expect(dernier, attendu,
        reason: '★ E8-c : la dernière barre doit correspondre au jour le plus '
            'récent (mesuré « $dernier », attendu « $attendu »)');
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  E8-d — LE FILTRE DE MÉTHODE SÉPARE LES SÉRIES
  // ═══════════════════════════════════════════════════════════════════════
  testWidgets('E8-d — autres méthodes ⇒ aucun point ; mêmes dates en '
      '`gradient` ⇒ points', (tester) async {
    final apres = _usine();

    // (1) Trois méthodes qui ne sont PAS le gradient global.
    await _semer(<Map<String, dynamic>>[
      _entreeJour(0, apres, methode: 'discipline_gradient'),
      _entreeJour(1, apres, methode: 'annulation_atypique'),
      _entreeJour(2, apres, methode: 'journee_atypique'),
    ]);
    await _monter(tester);

    expect(_hauteurs().length, 0,
        reason: '★ E8-d : aucune barre ne doit venir d\'une autre méthode '
            '(mesuré ${_hauteurs().length})');
    expect(_jours().length, 0,
        reason: '★ E8-d : aucun libellé de jour non plus');

    // (2) Contre-épreuve : mêmes dates, méthode `gradient`.
    await _semer(<Map<String, dynamic>>[
      _entreeJour(0, apres),
      _entreeJour(1, apres),
      _entreeJour(2, apres),
    ]);
    await _monter(tester);

    expect(_hauteurs().length, greaterThan(0),
        reason: '★ E8-d : témoin positif — les mêmes dates en `gradient` '
            'DOIVENT produire des barres (mesuré ${_hauteurs().length})');
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  E8-e — FIDÉLITÉ ET DISCRIMINATION DE LA SÉRIE AFFICHÉE
  //
  //  Cœur de « séries temporelles » : la hauteur d'une barre doit refléter la
  //  valeur journalisée de CE jour pour CE critère, et deux valeurs
  //  différentes doivent produire deux barres différentes.
  //
  //  Le facteur d'échelle n'est PAS recopié : il est éliminé par un RAPPORT.
  //  Les valeurs testées sont dérivées de `defauts` de production.
  // ═══════════════════════════════════════════════════════════════════════
  testWidgets('E8-e — hauteur proportionnelle à la valeur journalisée, et '
      'saturation basse de l\'affichage', (tester) async {
    const critere = 'forme';
    final defaut = IaPoidsAdaptatifs.defauts[critere]!;
    final moyenne = defaut * 1.2;
    final haute = defaut * 2.2;

    await _semer(<Map<String, dynamic>>[
      _entreeJour(0, _usineAvec(critere, defaut * 0.2)),
      _entreeJour(1, _usineAvec(critere, moyenne)),
      _entreeJour(2, _usineAvec(critere, haute)),
    ]);
    await _monter(tester);

    expect(_hauteurs().length, greaterThanOrEqualTo(3),
        reason: '★ E8-e : au moins 3 barres attendues, mesuré '
            '${_hauteurs().length}');

    // ★ La série de `forme` est identifiée par son LIBELLÉ, pas par sa
    //   position : le tri de production la place en 2ᵉ position (mesuré
    //   `[cote, forme, gains]`) et non en tête.
    final b = _serieDe(critere);
    expect(b.length, 3,
        reason: '★ E8-e : 3 jours journalisés ⇒ 3 barres pour `$critere` '
            '(mesuré ${b.length})');
    final h1 = b[0], h2 = b[1], h3 = b[2];
    expect(h2, greaterThan(h1),
        reason: '★ E8-e : valeur plus élevée ⇒ barre plus haute ($h1 → $h2)');
    expect(h3, greaterThan(h2),
        reason: '★ E8-e : monotonie stricte ($h2 → $h3)');

    // Proportionnalité, facteur d'échelle éliminé.
    expect(h3 / h2, closeTo(haute / moyenne, 0.02),
        reason: '★ E8-e : hauteurs proportionnelles aux valeurs '
            '(${h3 / h2} vs ${haute / moyenne}) — le graphe n\'invente aucune '
            'amplitude');

    // Saturation BASSE de l'affichage : deux valeurs sous le plancher visible
    // donnent la même hauteur. Le poids, lui, reste distinct côté service.
    await _semer(<Map<String, dynamic>>[
      _entreeJour(0, _usineAvec(critere, defaut * 0.2)),
      _entreeJour(1, _usineAvec(critere, defaut * 0.05)),
      _entreeJour(2, _usineAvec(critere, haute)),
    ]);
    await _monter(tester);
    final b2 = _serieDe(critere);
    expect(b2.length, 3,
        reason: '★ E8-e : 3 jours journalisés ⇒ 3 barres (mesuré ${b2.length})');
    expect(b2[0], equals(b2[1]),
        reason: '★ E8-e : deux valeurs sous le plancher d\'affichage donnent la '
            'MÊME hauteur (mesuré ${b2[0]} et ${b2[1]})');
    expect(b2[2], greaterThan(b2[1]),
        reason: '★ E8-e : la valeur haute reste discernable du plancher');
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  E8-f — DÉTECTION DE RUPTURE : UNE MARCHE EST VISIBLE, UN PLATEAU AUSSI
  // ═══════════════════════════════════════════════════════════════════════
  testWidgets('E8-f — plateau ⇒ barres égales ; rupture ⇒ dernière barre '
      'distincte', (tester) async {
    const critere = 'forme';
    final defaut = IaPoidsAdaptatifs.defauts[critere]!;
    final plateau = _usineAvec(critere, defaut * 1.5);

    // (1) Plateau.
    await _semer(<Map<String, dynamic>>[
      _entreeJour(0, plateau),
      _entreeJour(1, plateau),
      _entreeJour(2, plateau),
    ]);
    await _monter(tester);
    final p = _serieDe(critere);
    expect(p.length, 3,
        reason: '★ E8-f : 3 jours journalisés ⇒ 3 barres (mesuré ${p.length})');
    expect(p[2], equals(p[0]),
        reason: '★ E8-f : un plateau doit produire des barres égales ($p)');

    // (2) Rupture au dernier jour.
    await _semer(<Map<String, dynamic>>[
      _entreeJour(0, plateau),
      _entreeJour(1, plateau),
      _entreeJour(2, _usineAvec(critere, defaut * 0.9)),
    ]);
    await _monter(tester);
    final r = _serieDe(critere);
    expect(r.length, 3,
        reason: '★ E8-f : 3 jours journalisés ⇒ 3 barres (mesuré ${r.length})');
    expect(r[2], isNot(equals(r[1])),
        reason: '★ E8-f : la rupture du dernier jour doit être VISIBLE ($r) — '
            'sinon « détection de rupture » est sans support');
    expect(r[1], equals(r[0]),
        reason: '★ E8-f : les jours non rompus restent identiques');
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  E8-g — JOUR À PLUSIEURS ENTRÉES : CONSTAT MESURÉ, NON CORRIGÉ
  //
  //  ⚠️ CE TEST DOCUMENTE UN COMPORTEMENT, IL NE LE CORRIGE PAS.
  //     Le commentaire de production annonce « on garde la DERNIÈRE entrée
  //     gradient du jour ». La mesure dit l'inverse. Aucune correction n'est
  //     appliquée : les poids, formules et seuils sont protégés, et ce choix
  //     n'affecte QUE la représentation graphique, jamais un calcul de score.
  // ═══════════════════════════════════════════════════════════════════════
  testWidgets('E8-g — jour à deux entrées : l\'ANCIENNE est retenue (constat)',
      (tester) async {
    const critere = 'forme';
    final defaut = IaPoidsAdaptatifs.defauts[critere]!;
    final ancienne = _usineAvec(critere, defaut * 0.2);
    final recente = _usineAvec(critere, defaut * 2.2);
    final milieu = _usineAvec(critere, defaut * 1.2);

    // Série A : le jour 0 ne porte QUE la valeur ancienne.
    await _semer(<Map<String, dynamic>>[
      _entreeJour(0, ancienne),
      _entreeJour(1, milieu),
      _entreeJour(2, recente),
    ]);
    await _monter(tester);
    final a = _serieDe(critere);
    expect(a.length, 3,
        reason: '★ E8-g : 3 jours journalisés ⇒ 3 barres (mesuré ${a.length})');

    // Série B : le jour 0 porte DEUX entrées, l'ancienne (08 h) puis la
    // récente (20 h).
    await _semer(<Map<String, dynamic>>[
      _entreeJour(0, ancienne, heure: 8),
      _entreeJour(0, recente, heure: 20),
      _entreeJour(1, milieu),
      _entreeJour(2, recente),
    ]);
    await _monter(tester);
    final b = _serieDe(critere);
    expect(b.length, 3,
        reason: '★ E8-g : 3 jours journalisés ⇒ 3 barres (mesuré ${b.length})');

    // Discriminant : les deux valeurs candidates sont-elles discernables ?
    expect((a[2] - a[0]).abs(), greaterThan(0.1),
        reason: '★ E8-g : témoin — les deux valeurs doivent être franchement '
            'différentes pour que le test tranche (${a[0]} vs ${a[2]})');
    expect(b[0], closeTo(a[0], 0.01),
        reason: '★ E8-g : MESURÉ — la barre du jour 0 vaut l\'entrée la plus '
            'ANCIENNE (${b[0]} ≈ ${a[0]}), alors que le commentaire de '
            'production annonce la plus récente. Constat consigné, NON corrigé '
            '(aucun calcul de score affecté).');
    expect(b[0], isNot(closeTo(a[2], 0.01)),
        reason: '★ E8-g : contre-épreuve — ce n\'est pas la plus récente '
            '(${a[2]}) qui est retenue');
  });
}
