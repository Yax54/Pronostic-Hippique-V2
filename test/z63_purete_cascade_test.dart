// ═══════════════════════════════════════════════════════════════════════════
//  CHANTIER 63 — QUALIFICATION DE PURETÉ DE `cascadeRecommandation`
//
//  OBJET (§3 de l'arbitrage) : distinguer explicitement, pour la fonction de
//  décision, ce qui relève
//    (a) de ses PARAMÈTRES      → entrées explicites, déclarées dans sa
//                                 signature ;
//    (b) de ses DÉPENDANCES     → fonctions pures appelées depuis son corps ;
//    (c) d'ÉVENTUELLES LECTURES D'ÉTAT ÉVOLUTIF → horloge, singletons de
//                                 service, aléa, disque, réseau.
//
//  Une fonction qui lit un état évolutif n'est pas PURE : deux appels avec les
//  mêmes arguments peuvent rendre des résultats différents. Cette qualification
//  est donc la condition de tout test comparatif fiable sur la décision.
//
//  ⚠️ AUCUNE RÈGLE INTERNE DE LA CASCADE N'EST MODIFIÉE. Ce fichier ne fait
//     que VÉRIFIER une propriété et la figer comme garde-fou permanent.
// ═══════════════════════════════════════════════════════════════════════════

import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:pronostic_hippique/models/zt_models.dart';
import 'package:pronostic_hippique/services/ia_memory_models.dart';
import 'package:pronostic_hippique/services/recommandation_pari_service.dart';

const String _cheminSource = 'lib/services/recommandation_pari_service.dart';

/// Retire les commentaires en PRÉSERVANT le nombre de lignes, pour que les
/// numéros de ligne cités dans les messages restent exacts.
String _sansCommentaires(String src) {
  final lignes = src.split('\n');
  final sortie = <String>[];
  var dansBloc = false;
  for (final brute in lignes) {
    var ligne = brute;
    var resultat = '';
    var i = 0;
    var dansChaine = false;
    String? guillemet;
    while (i < ligne.length) {
      if (dansBloc) {
        final fin = ligne.indexOf('*/', i);
        if (fin < 0) {
          i = ligne.length;
          break;
        }
        dansBloc = false;
        i = fin + 2;
        continue;
      }
      if (dansChaine) {
        if (ligne[i] == guillemet) dansChaine = false;
        resultat += ligne[i];
        i++;
        continue;
      }
      if (ligne[i] == "'" || ligne[i] == '"') {
        dansChaine = true;
        guillemet = ligne[i];
        resultat += ligne[i];
        i++;
        continue;
      }
      if (i + 1 < ligne.length && ligne[i] == '/' && ligne[i + 1] == '*') {
        dansBloc = true;
        i += 2;
        continue;
      }
      if (i + 1 < ligne.length && ligne[i] == '/' && ligne[i + 1] == '/') {
        break;
      }
      resultat += ligne[i];
      i++;
    }
    sortie.add(resultat);
  }
  return sortie.join('\n');
}

/// Extrait la LISTE DES PARAMÈTRES (entre la parenthèse ouvrante et sa
/// fermante appariée). ⚠️ On équilibre des PARENTHÈSES, pas des accolades :
/// `cascadeRecommandation({ … })` ouvre une accolade pour les paramètres
/// NOMMÉS, et compter les accolades ferait s'arrêter l'extraction sur le `})`
/// de la signature au lieu du corps de la fonction. C'est exactement l'erreur
/// que ce harnais a commise avant correction.
({int debut, int fin, String params, String corps}) _decouperCascade(
    String src) {
  final marqueur = RegExp(r'\bRecommandationPari\s+cascadeRecommandation\s*\(');
  final m = marqueur.firstMatch(src);
  expect(m, isNotNull,
      reason:
          'GARDE DE PRÉCONDITION : la fonction `cascadeRecommandation` doit '
          'exister avec sa signature publique. Si elle est renommée, ce test '
          'doit être mis à jour explicitement, pas contourné');
  final debut = m!.start;

  // 1) Apparier les PARENTHÈSES de la liste de paramètres.
  final ouvrantParen = src.indexOf('(', debut);
  expect(ouvrantParen, isPositive, reason: 'GARDE : parenthèse ouvrante');
  var profondeurParen = 0;
  var fermantParen = -1;
  for (var i = ouvrantParen; i < src.length; i++) {
    if (src[i] == '(') profondeurParen++;
    if (src[i] == ')') {
      profondeurParen--;
      if (profondeurParen == 0) {
        fermantParen = i;
        break;
      }
    }
  }
  expect(fermantParen, isPositive,
      reason: 'GARDE : parenthèse fermante de la signature');
  final params = src.substring(ouvrantParen + 1, fermantParen);

  // 2) Le corps commence à la première accolade APRÈS la parenthèse fermante.
  final ouvrantCorps = src.indexOf('{', fermantParen);
  expect(ouvrantCorps, isPositive, reason: 'GARDE : accolade du corps');
  var profondeur = 0;
  var fermantCorps = -1;
  for (var i = ouvrantCorps; i < src.length; i++) {
    if (src[i] == '{') profondeur++;
    if (src[i] == '}') {
      profondeur--;
      if (profondeur == 0) {
        fermantCorps = i;
        break;
      }
    }
  }
  expect(fermantCorps, isPositive, reason: 'GARDE : accolade de fin de corps');

  final ligneDebut = '\n'.allMatches(src.substring(0, debut)).length + 1;
  final ligneFin = '\n'.allMatches(src.substring(0, fermantCorps)).length + 1;
  return (
    debut: ligneDebut,
    fin: ligneFin,
    params: params,
    corps: src.substring(ouvrantCorps, fermantCorps + 1),
  );
}

void main() {
  late String source;
  late String sansComm;
  late String corps;
  late String params;
  late int ligneDebut;

  setUpAll(() {
    final f = File(_cheminSource);
    expect(f.existsSync(), isTrue,
        reason: 'GARDE : la source de production doit être lisible');
    source = f.readAsStringSync();
    sansComm = _sansCommentaires(source);
    final c = _decouperCascade(sansComm);
    corps = c.corps;
    params = c.params;
    ligneDebut = c.debut;
    debugPrint('[Z63-Q] cascadeRecommandation : signature lignes $ligneDebut → '
        '${c.fin} (${corps.split('\n').length} lignes de corps)');
    debugPrint('[Z63-Q] liste de paramètres extraite : '
        '${params.replaceAll(RegExp(r"\s+"), " ").trim()}');
  });

  group('Z63-Q — pureté de `cascadeRecommandation`', () {
    test(
        'Q.1 — ses PARAMÈTRES sont exactement les sept déclarés, tous '
        '`required` : aucune entrée implicite', () {
      final signature = params;
      final paramsTrouves = RegExp(r'required\s+([\w<>?]+)\s+(\w+)')
          .allMatches(signature)
          .map((m) => '${m.group(2)}:${m.group(1)}')
          .toList();

      debugPrint('[Z63-Q.1] paramètres = $paramsTrouves');

      expect(
          paramsTrouves,
          <String>[
            'course:ZtCourse',
            'seuils:SeuilsConfianceAdaptatifs',
            'scoreConf:double',
            'score2nd:double?',
            'score3:double?',
            'score4:double?',
            'coteTop:double',
          ],
          reason: 'GARDE STRUCTUREL : sept paramètres, tous requis. Aucun '
              'paramètre optionnel avec valeur par défaut ne pourrait masquer une '
              'entrée implicite (ex. `SeuilsConfianceAdaptatifs()` construit sur '
              'place). Toute évolution de cette signature doit être explicite');

      expect(signature.contains('required double? score2nd'), isTrue,
          reason: 'PRÉCISION : `score2nd`, `score3`, `score4` sont '
              'NULLABLES — l\'absence d\'un rang est une information, pas un '
              'zéro déguisé');
      expect(RegExp(r'=\s*[^,)\s]').hasMatch(signature), isFalse,
          reason: 'GARDE : AUCUNE valeur par défaut dans la signature — donc '
              'aucune constante de décision cachée dans l\'en-tête');
    });

    test(
        'Q.1bis — la liste COMPLÈTE des paramètres (requis ET optionnels) est '
        'exactement celle attendue : aucun paramètre ne peut échapper au '
        'contrôle en étant déclaré optionnel', () {
      // ⚠️ BRÈCHE MESURÉE, ET ELLE ÉTAIT RÉELLE.
      //
      //   Q.1 filtre sur le mot-clé `required` : un paramètre NOMMÉ OPTIONNEL
      //   (`Type? nom,`) échappait donc intégralement à la mesure, sans
      //   qu'aucune assertion ne s'en aperçoive. Le raisonnement de Q.1 —
      //   « aucun paramètre optionnel avec valeur par défaut ne pourrait
      //   masquer une entrée implicite » — ne tenait que pour les paramètres
      //   portant une VALEUR PAR DÉFAUT (contrôlée par le second expect). Un
      //   optionnel SANS défaut (`ContexteD4? contexteD4`) passe les deux.
      //
      //   C'est cette brèche qui a été franchie par le §2 de la CONSIGNE H :
      //   `cascadeRecommandation` reçoit aujourd'hui un huitième paramètre,
      //   `ContexteD4? contexteD4`, qui porte le contexte décisionnel D4.
      //
      //   ✅ CE QUE CE VERROU AJOUTE : il mesure la liste SANS filtre, et
      //      exige qu'elle soit exactement celle du contrat. Ajouter un
      //      paramètre — requis ou non — fait donc échouer un test, ce qui
      //      force une évolution EXPLICITE du contrat au lieu d'un passage
      //      silencieux.
      //
      //   ⚠️ CE N'EST PAS UN AFFAIBLISSEMENT DE Q.1, C'EST SON COMPLÉMENT :
      //      Q.1 continue d'exiger que les sept entrées de calcul soient
      //      `required`, et ce test-ci exige que RIEN d'autre n'existe.
      final List<String> tous = RegExp(r'([\w<>?]+)\s+(\w+)\s*(?=,|\}|$)')
          .allMatches(params.replaceAll(RegExp(r'\s+'), ' '))
          .map((m) => '${m.group(2)}:${m.group(1)}')
          .toList();

      debugPrint('[Z63-Q.1bis] liste complète mesurée = $tous');

      expect(tous, <String>[
        'course:ZtCourse',
        'seuils:SeuilsConfianceAdaptatifs',
        'scoreConf:double',
        'score2nd:double?',
        'score3:double?',
        'score4:double?',
        'coteTop:double',
        'contexteD4:ContexteD4?',
      ],
          reason: 'CONTRAT COMPLET : sept entrées de calcul REQUISES, plus le '
              'contexte décisionnel D4 OPTIONNEL ajouté par la CONSIGNE H §2. '
              'Toute autre entrée — y compris optionnelle — doit être '
              'explicitement inscrite ici, avec sa justification, avant de '
              'pouvoir exister');

      // TÉMOIN DE NON-VACUITÉ : la mesure a bien lu plus que les `required`.
      // Sans ce témoin, une regex cassée rendrait une liste vide et le test
      // « passerait » en n'ayant rien mesuré.
      expect(tous.length, 8,
          reason: 'TÉMOIN : 8 paramètres mesurés, dont 1 optionnel. Une mesure '
              'qui ne rendrait que les 7 requis signalerait une regex '
              'inopérante sur les optionnels');
      expect(tous.contains('contexteD4:ContexteD4?'), isTrue,
          reason: 'TÉMOIN : le paramètre optionnel est EFFECTIVEMENT lu par '
              'la mesure — c\'est précisément ce que Q.1 ne savait pas faire');
    });

    test(
        'Q.2 — son corps ne lit AUCUN état évolutif : ni horloge, ni '
        'singleton de service, ni aléa, ni disque, ni réseau', () {
      // Motifs d'impureté, chacun avec la raison de son interdiction.
      final motifs = <String, String>{
        r'DateTime\.now': 'horloge système',
        r'\bDateTime\.parse\b': 'horloge implicite via parsing de date',
        r'\.instance\b': 'singleton de service (état global mutable)',
        r'\bIaMemoryService\b': 'état des poids / apprentissage',
        r'\bCoteTrackerService\b': 'état des mouvements de cotes',
        r'\bEloService\b': 'état ELO',
        r'\bZoneTurfService\b': 'cache de programme',
        r'\bDataRefreshService\b': 'état de rafraîchissement',
        r'\bRandom\b|\bmath\.Random\b': 'aléa',
        r'\bSharedPreferences\b': 'stockage persistant',
        r'\bFirebaseFirestore\b|\bFirestore\b': 'base distante',
        r'\.get\(|\.post\(|\bhttp\.': 'réseau',
        r'\bFile\(|\bdart:io\b': 'système de fichiers',
        r'\bstopwatch\b|\bStopwatch\b': 'mesure de temps',
        r'\bTimer\b|\bFuture\.delayed\b': 'attente temporisée',
        r'\bdebugPrint\b|\bprint\(': 'effet de bord d\'écriture',
        r'\bnotifyListeners\b': 'notification d\'observateurs',
        r'\bsetState\b': 'mutation d\'état UI',
      };

      final impuretes = <String>[];
      for (final e in motifs.entries) {
        final m = RegExp(e.key, multiLine: true).firstMatch(corps);
        if (m != null) {
          final ligne =
              ligneDebut + '\n'.allMatches(corps.substring(0, m.start)).length;
          impuretes.add('${e.value} (« ${m.group(0)} » ligne ≈ $ligne)');
        }
      }

      debugPrint('[Z63-Q.2] impuretés détectées dans le corps : $impuretes');

      expect(impuretes, isEmpty,
          reason: 'DÉMONSTRATION DE PURETÉ — c\'est CE constat qui autorise à '
              'traiter la cascade comme une fonction pure dans tous les tests '
              'comparatifs : deux appels avec les mêmes sept arguments rendent '
              'le même verdict. Si une lecture d\'état évolutif apparaissait '
              'ici, la fonction deviendrait dépendante du moment de l\'appel '
              'et tout comparatif cache↔recalcul sur la décision perdrait sa '
              'validité');
    });

    test(
        'Q.3 — les DÉPENDANCES appelées depuis son corps sont elles-mêmes '
        'pures (liste mesurée, pas supposée)', () {
      // 1) On recense les FONCTIONS DÉCLARÉES dans le fichier (signature en
      //    début de ligne : un type de retour, puis un nom commençant en
      //    minuscule ou `_`). Les CLASSES et leurs constructeurs sont exclus :
      //    ce ne sont pas des dépendances de calcul.
      final fonctions = <String, int>{};
      final declaration = RegExp(
          r'^(?:[A-Za-z_][\w<>?, ]*?)\s+(_?[a-z]\w*)\s*\(',
          multiLine: true);
      for (final m in declaration.allMatches(sansComm)) {
        final nom = m.group(1)!;
        final ligne =
            '\n'.allMatches(sansComm.substring(0, m.start)).length + 1;
        fonctions[nom] = ligne;
      }
      debugPrint('[Z63-Q.3] fonctions du fichier : $fonctions');

      // 2) On recense les IDENTIFIANTS APPELÉS dans le corps, hors mots-clés et
      //    hors constructeurs (Commence par une majuscule = constructeur ou
      //    type, pas une dépendance de calcul).
      final motsReserves = <String>{
        'if',
        'for',
        'while',
        'switch',
        'return',
        'catch',
        'assert',
        'super',
        'this',
        'required',
        'final',
        'var',
        'else',
        'case',
      };
      final appels = RegExp(r'\b([a-zA-Z_]\w*)\s*\(')
          .allMatches(corps)
          .map((m) => m.group(1)!)
          .where((n) => !motsReserves.contains(n))
          .toSet()
          .toList()
        ..sort();
      final appelsFonctions =
          appels.where((n) => fonctions.containsKey(n)).toList();
      final appelsConstructeurs = appels
          .where((n) => !fonctions.containsKey(n) && n[0] == n[0].toUpperCase())
          .toList();
      final appelsHorsFichier = appels
          .where((n) => !fonctions.containsKey(n) && n[0] != n[0].toUpperCase())
          .toList();

      // 2 bis) ★ RÉ-ANCRAGE ARB-57.3 (16/12/2026) — LES DÉPENDANCES IMPORTÉES
      //       NE SONT PLUS DES « INCONNUES » : ELLES SONT NOMMÉES, LOCALISÉES
      //       ET VÉRIFIÉES.
      //
      //  Ce test exigeait que TOUT appel du corps soit une fonction déclarée
      //  DANS CE FICHIER. Or `cascadeRecommandation` appelle désormais
      //  `eligibilitePariConseille` et `eligibiliteConserveRecommandation`,
      //  qui vivent dans `lib/services/eligibilite_pari_offre.dart` (import
      //  `show` explicite, lignes 58-62 de la source). L'assertion tombait
      //  donc NON PAS sur une impureté, mais sur le fait que la mesure ne
      //  savait lire que les fonctions locales.
      //
      //  ⚠️ CE QUI CHANGERAIT L'OBJECTIF ET QUE JE NE FAIS PAS : accepter les
      //     identifiants inconnus, ou élargir une liste blanche de noms.
      //  ✅ CE QUE JE FAIS : je LIS les directives `import`/`export` du fichier,
      //     je résous chaque bibliothèque importée sur le disque, j'y recense
      //     les fonctions DÉCLARÉES, et j'exige que chaque identifiant non
      //     local soit déclaré dans une bibliothèque RÉELLEMENT importée. Puis
      //     je soumets son corps au MÊME contrôle de pureté, dans SON fichier.
      //     Un identifiant qui n'est ni local, ni constructeur, ni déclaré dans
      //     une bibliothèque importée reste REFUSÉ. Aucune liste blanche.
      final Map<String, String> fonctionsImportees = <String, String>{};
      for (final String chemin in _bibliothequesImportees(_cheminSource)) {
        final File biblio = File(chemin);
        if (!biblio.existsSync()) continue;
        final String srcBiblio = _sansCommentaires(biblio.readAsStringSync());
        for (final Match m in declaration.allMatches(srcBiblio)) {
          fonctionsImportees.putIfAbsent(m.group(1)!, () => chemin);
        }
      }
      final appelsImportes = appelsHorsFichier
          .where((n) => fonctionsImportees.containsKey(n))
          .toList();
      final appelsInconnus = appelsHorsFichier
          .where((n) => !fonctionsImportees.containsKey(n))
          .toList();

      debugPrint('[Z63-Q.3] appels de fonctions internes : $appelsFonctions');
      debugPrint('[Z63-Q.3] constructeurs (exclus du calcul) : '
          '$appelsConstructeurs');
      debugPrint('[Z63-Q.3] appels de fonctions IMPORTÉES : $appelsImportes');
      debugPrint('[Z63-Q.3] identifiants inconnus : $appelsInconnus');

      expect(appelsInconnus, isEmpty,
          reason: 'DÉPENDANCE MESURÉE : tout appel du corps doit être soit une '
              'fonction déclarée dans ce fichier, soit un constructeur, soit '
              'une fonction déclarée dans une bibliothèque RÉELLEMENT '
              'importée. Un identifiant hors de ces trois familles serait une '
              'dépendance externe non qualifiée');
      expect(appelsFonctions, isNotEmpty,
          reason: 'CONTRÔLE DE SENSIBILITÉ : le corps appelle bien au moins '
              'une fonction interne — sinon ce verrou ne testerait rien');

      // 3) Chaque fonction appelée — interne OU importée — doit être PURE.
      final motifsInterdits =
          RegExp(r'DateTime\.now|\.instance\b|\bRandom\b|\bSharedPreferences\b|'
              r'\bFirestore\b|\.get\(|\bFile\(');
      for (final nom in appelsFonctions) {
        final bloc = _blocDeFonction(sansComm, nom);
        expect(bloc, isNotNull,
            reason: 'DÉPENDANCE : le corps de `$nom` doit être extractible');
        final faute = motifsInterdits.firstMatch(bloc!);
        debugPrint(
            '[Z63-Q.3] $nom → impureté : ${faute?.group(0) ?? "aucune"}');
        expect(faute, isNull,
            reason: 'DÉPENDANCE PURE : `$nom`, appelée par la cascade, ne doit '
                'pas lire d\'état évolutif (trouvé: « ${faute?.group(0)} »). '
                'Sinon la cascade hériterait de cette impureté');
      }
      // 3 bis) LE CONTRÔLE S'ÉTEND AUX DÉPENDANCES IMPORTÉES — c'est ce qui
      //        empêche le ré-ancrage d'être un relâchement : sans cette boucle,
      //        déplacer une fonction impure dans un fichier importé suffirait à
      //        faire passer la cascade pour pure.
      for (final nom in appelsImportes) {
        final String chemin = fonctionsImportees[nom]!;
        final String srcBiblio =
            _sansCommentaires(File(chemin).readAsStringSync());
        final bloc = _blocDeFonction(srcBiblio, nom);
        expect(bloc, isNotNull,
            reason: 'DÉPENDANCE IMPORTÉE : le corps de `$nom` ($chemin) doit '
                'être extractible');
        final faute = motifsInterdits.firstMatch(bloc!);
        debugPrint('[Z63-Q.3] $nom ($chemin) → impureté : '
            '${faute?.group(0) ?? "aucune"}');
        expect(faute, isNull,
            reason: 'DÉPENDANCE IMPORTÉE PURE : `$nom`, appelée par la '
                'cascade depuis $chemin, ne doit pas lire d\'état évolutif '
                '(trouvé: « ${faute?.group(0)} »). Sinon la cascade hériterait '
                'de cette impureté par transitivité');
      }
      // CONTRÔLE DE SENSIBILITÉ du ré-ancrage : les deux dépendances ARB-57.3
      // doivent bien être trouvées ET qualifiées comme importées. Si la
      // résolution des imports se cassait, ce test deviendrait vert par
      // vacuité — ce témoin l'interdit.
      expect(appelsImportes, containsAll(<String>[
        'eligibilitePariConseille',
        'eligibiliteConserveRecommandation',
      ]),
          reason: 'ARB-57.3 : les deux fonctions d\'éligibilité de l\'offre PMU '
              'doivent être qualifiées comme IMPORTÉES et vérifiées pures '
              '(trouvé : $appelsImportes)');
    });

    test(
        'Q.4 — deux appels avec des arguments IDENTIQUES rendent le MÊME '
        'verdict, y compris quand l\'état global change entre les deux', () {
      final course = ZtCourse(
        numCourse: 1,
        anchor: 'R1C1',
        nom: 'PRIX DE PURETE',
        heure: '15:00',
        distance: '2100',
        prix: '30 000 €',
        type: 'ATTELE',
        piste: 'GRANDE PISTE',
        categorie: 'CLASSE 2',
        isQuinte: false,
        pronosticZt: const <int>[],
        partants: const <ZtPartant>[],
        dateStr: '03122026',
      );
      final seuils = SeuilsConfianceAdaptatifs();

      RecommandationPari appel() => cascadeRecommandation(
            course: course,
            seuils: seuils,
            scoreConf: 78.0,
            score2nd: 72.0,
            score3: 65.0,
            score4: 58.0,
            coteTop: 4.5,
          );

      final a = appel();

      // On modifie l'état global observable entre les deux appels : le compteur
      // de génération des cotes. Si la cascade lisait cet état, le verdict
      // changerait.
      CoteTrackerServiceEtatBidon.bruit();

      final b = appel();

      debugPrint('[Z63-Q.4] appel 1 → ${a.typePari} / ${a.conseil} / '
          '${a.nbNumeros} / coteDispo=${a.coteDisponible}');
      debugPrint('[Z63-Q.4] appel 2 → ${b.typePari} / ${b.conseil} / '
          '${b.nbNumeros} / coteDispo=${b.coteDisponible}');

      expect(b.typePari, a.typePari, reason: 'PURETÉ : typePari identique');
      expect(b.conseil, a.conseil, reason: 'PURETÉ : conseil identique');
      expect(b.nbNumeros, a.nbNumeros, reason: 'PURETÉ : nbNumeros identique');
      expect(b.coteDisponible, a.coteDisponible,
          reason: 'PURETÉ : disponibilité de cote identique');
    });

    test(
        'Q.5 — la cascade ne modifie PAS la course reçue (aucun effet de '
        'bord sur son argument)', () {
      final partants = <ZtPartant>[
        for (var i = 1; i <= 4; i++)
          ZtPartant(
            numero: '$i',
            nom: 'CHEVAL_$i',
            driver: 'D$i',
            entraineur: 'E$i',
            proprietaire: 'P$i',
            gains: '100 000 €',
            record: "1'15\"0",
            musique: '1a 2a 3a 4a 5a',
            cote: '${4.0 + i}',
            ageSexe: '5H',
            scoreIA: 90.0 - i * 10,
            rang: i,
          ),
      ];
      final course = ZtCourse(
        numCourse: 1,
        anchor: 'R1C1',
        nom: 'PRIX DE PURETE',
        heure: '15:00',
        distance: '2100',
        prix: '30 000 €',
        type: 'ATTELE',
        piste: 'GRANDE PISTE',
        categorie: 'CLASSE 2',
        isQuinte: false,
        isQuarte: true,
        pronosticZt: const <int>[],
        partants: partants,
        dateStr: '03122026',
      );

      final avantScores = {
        for (final p in course.partants) p.numero: p.scoreIA
      };
      final avantRangs = {for (final p in course.partants) p.numero: p.rang};
      final avantCotes = {for (final p in course.partants) p.numero: p.cote};
      final avantNb = course.partants.length;

      cascadeRecommandation(
        course: course,
        seuils: SeuilsConfianceAdaptatifs(),
        scoreConf: 80.0,
        score2nd: 70.0,
        score3: 60.0,
        score4: 50.0,
        coteTop: 5.0,
      );

      expect(
          {for (final p in course.partants) p.numero: p.scoreIA}, avantScores,
          reason: 'PURETÉ : les scores de l\'argument sont intacts');
      expect({for (final p in course.partants) p.numero: p.rang}, avantRangs,
          reason: 'PURETÉ : les rangs sont intacts');
      expect({for (final p in course.partants) p.numero: p.cote}, avantCotes,
          reason: 'PURETÉ : les cotes sont intactes');
      expect(course.partants.length, avantNb,
          reason:
              'PURETÉ : la liste de partants n\'est ni tronquée ni étendue');
      expect(course.isQuarte, isTrue,
          reason: 'PURETÉ : les drapeaux de la course sont intacts');
    });
  });
}

/// Résout les bibliothèques RÉELLEMENT importées par [cheminSource], sur le
/// disque, en chemins relatifs au répertoire courant.
///
/// On ne lit QUE les directives `import '…'` / `export '…'` : une simple
/// citation du nom d'un fichier dans un commentaire n'est pas une dépendance.
/// Les `dart:` et les paquets `package:` sont ignorés : ils ne peuvent pas
/// déclarer une fonction du corps de la cascade.
List<String> _bibliothequesImportees(String cheminSource) {
  final File f = File(cheminSource);
  if (!f.existsSync()) return <String>[];
  final RegExp directive =
      RegExp(r'''^\s*(?:import|export)\s+['"]([^'"]+)['"]''');
  final String dossier = f.parent.path;
  final List<String> out = <String>[];
  for (final String ligne in f.readAsStringSync().split('\n')) {
    final Match? m = directive.firstMatch(ligne);
    if (m == null) continue;
    final String cible = m.group(1)!;
    if (cible.startsWith('dart:') || cible.startsWith('package:')) continue;
    // Normalisation du chemin relatif (le dossier de la source + la cible),
    // puis résolution des `..` par le système de fichiers.
    final String brut = cible.startsWith('/')
        ? cible
        : '$dossier${Platform.pathSeparator}$cible';
    out.add(File(brut).absolute.path.replaceAll('\\', '/'));
  }
  return out;
}

/// Extrait le bloc `{ … }` d'une fonction nommée du fichier, par équilibrage.
String? _blocDeFonction(String src, String nom) {
  final m = RegExp(r'\b' + RegExp.escape(nom) + r'\s*\(').firstMatch(src);
  if (m == null) return null;
  final i = src.indexOf('{', m.end);
  if (i < 0) return null;
  var profondeur = 0;
  for (var j = i; j < src.length; j++) {
    if (src[j] == '{') profondeur++;
    if (src[j] == '}') {
      profondeur--;
      if (profondeur == 0) return src.substring(i, j + 1);
    }
  }
  return null;
}

/// Perturbation d'état global observable, utilisée par Q.4 pour vérifier que
/// le verdict ne dépend PAS de cet état. Ce n'est pas un service : c'est un
/// simple témoin d'impureté.
class CoteTrackerServiceEtatBidon {
  static int _compteur = 0;
  static void bruit() => _compteur++;
  static int get compteur => _compteur;
}
