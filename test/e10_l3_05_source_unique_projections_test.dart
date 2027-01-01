// ═══════════════════════════════════════════════════════════════════════════
//  É10 — OBLIGATION §E n° 7 / E10-L3-05
//
//  « SOURCE COMMUNE DES PROJECTIONS »
//  Énoncé du registre (l.928) :
//      « les projections sont exercées (`l3_e8_projection_auras_test.dart`, 21),
//        mais aucune contre-épreuve n'établit qu'elles lisent toutes la MÊME
//        source et non des copies divergentes »
//  Obligation résiduelle : « une garde structurelle nommant la source unique et
//  interdisant une seconde ».
//
//  ── CE QUE CETTE GARDE ÉTABLIT ───────────────────────────────────────────
//
//  ① NOMMER la source unique : `SourceProjections` (`lib/services/source_projections.
//     dart`), singleton `SourceProjections.instance`, institué par É9 brique 1.
//  ② INTERDIRE une seconde source : aucun autre détenteur de projection en
//     mémoire, une seule table de cache/lectures en vol dans `lib/`.
//  ③ UN SEUL CALCUL de la projection et de l'aura : `_auraDe` n'est défini
//     qu'une fois dans `projection_pronostics_pmu.dart`, et `decouper` LIT
//     l'aura du classement complet au lieu de la recalculer (S5 le vérifie déjà
//     fonctionnellement : auras identiques quel que soit le nombre demandé).
//  ④ UN SEUL SERVICE CONSTRUIT depuis un dépôt : `ProjectionPronosticsService(
//     depot:)` n'est instancié qu'à UN endroit hors définition, la fabrique de
//     la source. — voir X.4 : l'exception `fenetre_explication_aura.dart` est
//     MESURÉE et QUALIFIÉE, elle ne produit aucune projection.
//
//  Aucune ligne de production n'est modifiée. Aucun test existant n'est
//  affaibli : les 11 tests S1–S11 de `l3_e9_brique1_source_projections_test.
//  dart` (source partagée, profondeur, découpage, invalidation) restent la
//  preuve FONCTIONNELLE ; cette garde est la preuve STRUCTURELLE exigée.
// ═══════════════════════════════════════════════════════════════════════════
library;

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

// ─────────────────────────── Outils de lecture de sources ───────────────────

String _lire(String chemin) => File(chemin).readAsStringSync();

/// `lib/` tel qu'il est sur le disque : tous les `.dart`, chemin relatif normalisé.
List<File> _fichiersLib() => Directory('lib')
    .listSync(recursive: true)
    .whereType<File>()
    .where((File f) => f.path.endsWith('.dart'))
    .toList()
  ..sort((File a, File b) => a.path.compareTo(b.path));

/// Texte sans les lignes de commentaire `//` (les `///` sont aussi retirés),
/// les lignes vides étant conservées pour que les index restent lisibles.
String _sansCommentaires(String src) => src
    .split('\n')
    .where((String l) => !l.trimLeft().startsWith('//'))
    .join('\n');

/// La DÉCLARATION de la classe `SourceProjections` peut être écrite avec des
/// annotations au-dessus ; on cherche la borne de la ligne, pas le début de
/// ligne absolu. Les motifs sont donc ancrés sur `\n` ou sur le début du texte.

/// Occurrences d'un motif dans un texte, avec le chemin du fichier.
List<String> _occurrences(String motif, {String? dans}) {
  final List<String> trouvees = <String>[];
  final Iterable<File> cibles =
      dans == null ? _fichiersLib() : <File>[File(dans)];
  for (final File f in cibles) {
    final String code = _sansCommentaires(f.readAsStringSync());
    final int n = RegExp(motif).allMatches(code).length;
    if (n > 0) trouvees.add('${f.path} ($n)');
  }
  return trouvees;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('L3-05 — E10-L3-05 : une seule source de projections', () {
    // ─────────────────────────────────────────────────────────────────────
    //  X.1 — LA SOURCE UNIQUE EST NOMMÉE, ET ELLE EST UNIQUE.
    // ─────────────────────────────────────────────────────────────────────
    test('X.1 la source unique est NOMMÉE : un seul `SourceProjections`, '
        'un seul singleton `instance`, dans un seul fichier', () {
      final String src = _lire('lib/services/source_projections.dart');

      // ① la classe et son singleton existent, nommés.
      expect(RegExp(r'class SourceProjections\b').allMatches(src).length,
          equals(1),
          reason: 'MESURÉ : la classe `SourceProjections` est définie une fois');
      expect(src.contains('static final SourceProjections instance'),
          isTrue,
          reason: 'MESURÉ : le singleton `SourceProjections.instance` est la '
              'source nommée');
      // ignore: avoid_print
      print('X.1 SourceProjections.instance défini dans lib/services/'
          'source_projections.dart');

      // ② Une SEULE définition de classe dans tout `lib/`.
      final List<String> classes =
          _occurrences(r'class SourceProjections\b');
      // ignore: avoid_print
      print('X.1 définitions de la classe SourceProjections dans lib/ : '
          '$classes');
      expect(classes.length, equals(1),
          reason: 'CONTRE-ÉPREUVE : une SECONDE classe `SourceProjections` '
              'serait une seconde source divergente');

      // ③ Un SEUL singleton dans tout `lib/`.
      final List<String> singletons =
          _occurrences(r'static final SourceProjections instance');
      // ignore: avoid_print
      print('X.1 singletons dans lib/ : $singletons');
      expect(singletons.length, equals(1),
          reason: 'CONTRE-ÉPREUVE : un second singleton créerait un état de '
              'cache parallèle');
    });

    // ─────────────────────────────────────────────────────────────────────
    //  X.2 — AUCUNE SECONDE TABLE DE PROJECTIONS EN MÉMOIRE.
    // ─────────────────────────────────────────────────────────────────────
    test('X.2 aucune SECONDE source en mémoire : un seul détenteur de '
        '`ProjectionPronostics` dans une collection, dans tout lib/', () {
      // Les déclarations génériques qui retiennent des projections.
      final List<String> collections =
          _occurrences(r'Map<\s*String\s*,\s*(?:Future<\s*)?ProjectionPronostics');
      // ignore: avoid_print
      print('X.2 tables de projections dans lib/ : '
          '${collections.isEmpty ? "aucune" : collections}');
      expect(collections.length, equals(1),
          reason: 'CONTRE-ÉPREUVE : les tables de la source unique sont '
              '`_cache` et `_enVol`, TOUTES DEUX dans source_projections.dart. '
              'Une table ailleurs serait une SECONDE source (copies divergentes) '
              '— c\'est exactement ce que §3 interdit. Trouvé : $collections');
      expect(collections.single,
          startsWith('lib/services/source_projections.dart'),
          reason: 'la ou les tables sont dans la source unique');

      // Aucun `cache` de type `ProjectionPronostics` hors de la source.
      final List<String> singletonsAilleurs = _occurrences(
              r'SourceProjections\.instance',
              dans: null)
          .where((String e) => !e.startsWith('lib/services/source_projections'))
          .toList();
      // ignore: avoid_print
      print('X.2 usages de SourceProjections.instance hors de la source : '
          '$singletonsAilleurs');
      // Les seuls usages admis hors de la source sont les INVALIDATIONS
      // (reset, restauration), le pont de lecture et les trois expressions
      // d'observation strictement délimitées du LOT 9 (widget Android).
      // Aucune permission générale de calcul, d'invalidation ou de cache
      // parallèle n'est attribuée à main.dart.
      final codeMain = _sansCommentaires(_lire('lib/main.dart'));
      // Autorisation par EXPRESSION, non par simple présence d'un mot.
      // Toute quatrième occurrence ou autre accès doit faire échouer.
      final usages = RegExp(r'SourceProjections\.instance[^;\n]*')
          .allMatches(codeMain)
          .map((m) => m.group(0)!)
          .toList();
      expect(usages, orderedEquals(<String>[
        'SourceProjections.instance.actualisations.value?.cle',
        'SourceProjections.instance.actualisations.addListener(_projectionWidget)',
        'SourceProjections.instance.actualisations.removeListener(_projectionWidget)',
      ]), reason: 'LOT 9 : écoute seule, abonnement et désabonnement uniques');
      expect(RegExp(r'SourceProjections\s*\.\s*instance\b')
          .allMatches(codeMain).length, 3,
          reason: 'Aucun autre accès, même reformaté, depuis main.dart');
      final compact = codeMain.replaceAll(RegExp(r'\s+'), ' ');
      expect(compact, contains(
          'void _projectionWidget() { final cle = '
          'SourceProjections.instance.actualisations.value?.cle; '
          'if (cle != null && WidgetService.instance.cible == cle) { '
          '_rafraichirWidget(); } }'),
          reason: 'Limiter le rafraîchissement à la cible publiée');
      final src = _sansCommentaires(_lire(
          'lib/services/source_projections.dart'));
      expect(src, contains('ValueListenable<({String cle, int revision})?> '
          'get actualisations => _actualisations;'),
          reason: 'Le flux exposé aux consommateurs est en lecture seule');
      expect(compact, contains('void initState() { super.initState(); '
          'SourceProjections.instance.actualisations.addListener(_projectionWidget);'),
          reason: 'Abonnement au montage de MainNavigation');
      expect(compact, contains('void dispose() { '
          'SourceProjections.instance.actualisations.removeListener(_projectionWidget);'),
          reason: 'Désabonnement à la destruction de MainNavigation');
      for (final String e in singletonsAilleurs) {
        final String fichier = e.split(' (')[0];
        if (fichier == 'lib/main.dart') continue; // Contrôle plus strict ci-dessus.
        final String code = _sansCommentaires(_lire(fichier));
        final bool invalide = code.contains('SourceProjections.instance'
            '.invaliderTout()');
        final bool lit = code.contains('SourceProjections.instance'
            '.obtenir');
        final bool publication =
            (fichier == 'lib/services/raccordement_t10.dart' ||
             fichier == 'lib/services/persistance_actualisation_t0.dart') &&
            code.contains('SourceProjections.instance.invalider(cleIdentite)');
        expect(invalide || lit || publication, isTrue,
            reason: 'MESURÉ : un usage hors source ne doit être qu\'une '
                'invalidation ou une lecture par la source. Trouvé dans '
                '$fichier');
      }
    });

    // ─────────────────────────────────────────────────────────────────────
    //  X.3 — UN SEUL CALCUL : l'aura n'est définie qu'une fois, et le
    //        découpage LIT l'aura du classement complet.
    // ─────────────────────────────────────────────────────────────────────
    test('X.3 un seul calcul d\'aura : `_auraDe` défini une fois, et '
        '`decouper` relit l\'aura du classement complet', () {
      final String proj =
          _lire('lib/services/projection_pronostics_pmu.dart');
      final String code = _sansCommentaires(proj);

      // ① Une seule DÉFINITION de `_auraDe`.
      final int definitions = RegExp(r'static\s+Aura\s+_auraDe\(')
          .allMatches(code)
          .length;
      // ignore: avoid_print
      print('X.3 définitions `static Aura _auraDe(` = $definitions');
      expect(definitions, equals(1),
          reason: 'MESURÉ : un seul calcul d\'aura — une seconde définition '
              'serait un second calcul concurrent');

      // ② Aucune autre construction d'aura en dehors de ce calcul unique :
      //    `Aura` est un `enum`, sa construction n'a lieu que dans le bloc
      //    d'attribution (`Aura.jaune` / `Aura.rouge`), qui est le seul endroit
      //    où une aura est DÉCIDÉE.
      final int jaune = RegExp(r'\bAura\.jaune\b').allMatches(code).length;
      final int rouge = RegExp(r'\bAura\.rouge\b').allMatches(code).length;
      // ignore: avoid_print
      print('X.3 attributions d\'aura : jaune=$jaune rouge=$rouge '
          '(bloc d\'attribution unique, l.755-763)');
      expect(jaune, equals(1),
          reason: 'MESURÉ : `Aura.jaune` est attribuée à UN seul endroit');
      expect(rouge, equals(1),
          reason: 'MESURÉ : `Aura.rouge` est attribuée à UN seul endroit');

      // Aucun autre fichier de CALCUL ne DÉCIDE une aura.
      //
      //  ⚠️ Le périmètre est `lib/services/` : les widgets AFFICHENT l'aura en
      //     lisant l'enum (`Aura.jaune` ⇒ couleur), ce n'est pas une décision.
      //     La mesure qui le démontre est faite juste après : aucun widget ne
      //     construit d'`AttributionAura`.
      final List<String> decideurs = _occurrences(r'\bAura\.(jaune|rouge)\b')
          .where((String e) => e.startsWith('lib/services/'))
          .toList();
      // ignore: avoid_print
      print('X.3 fichiers de CALCUL décidant une aura (lib/services) : '
          '$decideurs');
      expect(decideurs.length, equals(1),
          reason: 'CONTRE-ÉPREUVE : une seconde décision d\'aura dans le calcul '
              'serait un second calcul concurrent de la source unique');
      expect(decideurs.single,
          startsWith('lib/services/projection_pronostics_pmu.dart'),
          reason: 'la décision d\'aura est dans le seul pipeline de projection');

      // TÉMOIN : l'affichage ne décide pas — aucun `AttributionAura(` hors du
      // service de projection.
      final List<String> attributions = _occurrences(r'AttributionAura\(')
          .where((String e) =>
              !e.startsWith('lib/services/projection_pronostics_pmu.dart'))
          .toList();
      // ignore: avoid_print
      print('X.3 constructions d\'AttributionAura hors projection : '
          '$attributions');
      expect(attributions, isEmpty,
          reason: 'CONTRE-ÉPREUVE : une attribution d\'aura hors du service de '
              'projection serait un second calcul');

      // TÉMOIN : `_auraDe` ne fait que RELIRE ce qui est déjà porté.
      final int debutAuraDe = code.indexOf('static Aura _auraDe(');
      expect(debutAuraDe, greaterThan(-1));
      final String corpsAuraDe = code.substring(
          debutAuraDe, (debutAuraDe + 320).clamp(0, code.length));
      final int lireDansAuraDe =
          RegExp(r'return p\.aura;').allMatches(corpsAuraDe).length;
      final int totalRelu = RegExp(r'return p\.aura;').allMatches(code).length;
      // ignore: avoid_print
      print('X.3 relectures `return p.aura;` : $totalRelu au total, dont '
          '$lireDansAuraDe dans `_auraDe`');
      expect(lireDansAuraDe, equals(1),
          reason: 'MESURÉ : `_auraDe` CONSTATE l\'aura du classement B '
              '(`return p.aura;`), elle ne la recalcule pas');
      expect(totalRelu, greaterThanOrEqualTo(1),
          reason: 'MESURÉ : au moins une relecture — le découpage relit lui '
              'aussi le classement complet');

      // ③ `decouper` relit l'aura du classement complet (pas de recalcul).
      final int decouper = code.indexOf('ProjectionPronostics decouper(');
      expect(decouper, greaterThan(0),
          reason: 'MESURÉ : `decouper` existe et est la seule opération de '
              'découpage');
      final String corpsDecouper =
          code.substring(decouper, (decouper + 2600).clamp(0, code.length));
      expect(corpsDecouper.contains('auraDe(') ||
              corpsDecouper.contains('aura: auraDe'),
          isTrue,
          reason: 'MESURÉ : `decouper` lit l\'aura DÉJÀ portée par le '
              'classement complet — il ne la recalcule pas');
      expect(corpsDecouper.contains('_auraDe('), isFalse,
          reason: 'CONTRE-ÉPREUVE : `decouper` ne doit JAMAIS rappeler '
              '`_auraDe` — sinon deux profondeurs produiraient deux calculs '
              'divergents (S5 de la source unique)');
    });

    // ─────────────────────────────────────────────────────────────────────
    //  X.4 — UN SEUL SERVICE DEPUIS UN DÉPÔT (fabrique), avec l'exception
    //        MESURÉE de la fenêtre d'explication — qualifiée, pas ignorée.
    // ─────────────────────────────────────────────────────────────────────
    test('X.4 le service de projection est construit à UN seul endroit de '
        'production ; l\'exception mesurée ne produit aucune projection', () {
      final List<String> constructions =
          _occurrences(r'ProjectionPronosticsService\(');
      // ignore: avoid_print
      print('X.4 `ProjectionPronosticsService(` dans lib/ : $constructions');

      // La définition du constructeur n'est pas une instanciation : on
      // l'exclut en ne retenant QUE les occurrences hors du fichier de
      // définition (toute occurrence dans `projection_pronostics_pmu.dart` est
      // la déclaration `const ProjectionPronosticsService({required DepotSqlite
      // depot})`).
      final List<String> instanciations = <String>[];
      for (final File f in _fichiersLib()) {
        if (f.path.endsWith('projection_pronostics_pmu.dart')) continue;
        final String code = _sansCommentaires(f.readAsStringSync());
        for (final RegExpMatch _
            in RegExp(r'ProjectionPronosticsService\(').allMatches(code)) {
          instanciations.add(f.path);
        }
      }
      final Map<String, int> parFichier = <String, int>{};
      for (final String p in instanciations) {
        parFichier[p] = (parFichier[p] ?? 0) + 1;
      }
      // ignore: avoid_print
      print('X.4 instanciations réelles hors définition : $parFichier');
      expect(parFichier.containsKey('lib/services/source_projections.dart'),
          isTrue,
          reason: 'MESURÉ : la fabrique de la source est l\'un des points de '
              'construction');

      // ── L'EXCEPTION MESURÉE : `fenetre_explication_aura.dart` ────────────
      //
      //  `[MESURÉ]` ce fichier construit un service depuis le dépôt pour
      //  appeler `expliquer()`. Il ne demande AUCUNE projection : il n'ouvre ni
      //  cache, ni classement, ni aura. L'exigence porte sur les PROJECTIONS ;
      //  cette construction est donc qualifiée ici plutôt que passée sous
      //  silence.
      if (parFichier.containsKey(
          'lib/widgets/ia/fenetre_explication_aura.dart')) {
        final String aura = _sansCommentaires(
            _lire('lib/widgets/ia/fenetre_explication_aura.dart'));
        expect(aura.contains('ProjectionPronosticsService(depot: depot)'),
            isTrue,
            reason: 'l\'exception mesurée est bien celle identifiée');
        expect(aura.contains('.expliquer('), isTrue,
            reason: 'elle n\'appelle que `expliquer()`');
        expect(aura.contains('.projeter('), isFalse,
            reason: 'CONTRE-ÉPREUVE : elle n\'appelle JAMAIS `projeter` — elle '
                'ne produit donc aucune projection et ne constitue pas une '
                'seconde source');
        // ignore: avoid_print
        print('X.4 exception QUALIFIÉE : fenetre_explication_aura.dart '
            'construit un service pour `expliquer()` seulement, '
            '0 appel à `projeter(`');
      }

      // Aucun autre fichier que ces deux-là.
      final Set<String> admis = <String>{
        'lib/services/source_projections.dart',
        'lib/widgets/ia/fenetre_explication_aura.dart',
      };
      final Set<String> intrus =
          parFichier.keys.toSet().difference(admis);
      // ignore: avoid_print
      print('X.4 fichiers NON admis : $intrus');
      expect(intrus, isEmpty,
          reason: 'CONTRE-ÉPREUVE : tout autre fichier construisant un '
              'service depuis un dépôt serait une SECONDE source de lecture des '
              'projections');
    });
  });
}
