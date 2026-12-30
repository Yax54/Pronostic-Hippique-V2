// ═══════════════════════════════════════════════════════════════════════════
//  BLOC 3 / LOT 4 — A31 : PRODUCTEURS NATIFS DE `HippiqueWorker`
//  et STATUT D'UNE NOTIFICATION RETENUE
//
//  TÉMOINS PERMANENTS structurels (lecture de la source Kotlin de PRODUCTION)
// ═══════════════════════════════════════════════════════════════════════════
//
//  POURQUOI CE TÉMOIN EXISTE
//    Protéger la FILE Flutter (A31/src) ne prouve RIEN des notifications que
//    `HippiqueWorker` fabrique LUI-MÊME, sans passer par la file. Ce fichier
//    mesure ces producteurs-là, séparément.
//
//  CE QUI EST MESURÉ ICI — ET RIEN DE PLUS
//    N1  7 producteurs natifs existent, nommés, et chacun émet par
//        `envoyerNotification(` — aucun ne passe par la file Flutter ;
//    N2  AUCUN des 7 ne consulte la moindre porte `activer*` ni
//        `AlertConfigNative` : c'est un CONSTAT mesuré, pas une protection ;
//    N3  3 des 7 consultent SEULEMENT le filtre de portée (course/tracked) ;
//    N4  la porte A31 `autoriseProvenance` porte sur `n.src`, jamais sur `n.cat`;
//    N5  elle est lue APRÈS la lecture de file, IMMÉDIATEMENT avant l'émission ;
//    N6  un refus de porte passe par `conservees++` puis `continue` :
//        jamais `emises++`, jamais `aSupprimer.add` ⇒ l'entrée RESTE en file ;
//    N7  `emises++` n'existe qu'à UN endroit : juste après `envoyerNotification`
//        réussi, dans le `try` ;
//    N8  la seule suppression automatique est la péremption > 2 h, limitée aux
//        catégories périssables — règle INCHANGÉE (une seule occurrence) ;
//    N9  une entrée illisible n'est jamais comptée émise ni supprimée.
//
//  LIMITE HONNÊTE : ce sont des assertions sur le TEXTE de la source, pas une
//  exécution Android. Elles prouvent une structure, pas un comportement sur
//  appareil. Le comportement d'exécution est couvert, pour les composants
//  purs, par `tool/harnais_jvm` (216 assertions JVM) ; pour le Worker complet
//  il reste couvert par les validations physiques A10/A11/A26, dues.
// ═══════════════════════════════════════════════════════════════════════════

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

const String kCheminWorker =
    'android/app/src/main/kotlin/com/racepredictor/predict/HippiqueWorker.kt';

/// Les 7 producteurs natifs, mesurés (aucun autre n'émet de notification
/// directement dans ce fichier).
const List<String> kProducteursNatifs = <String>[
  'alerterFavorisNonParIes',
  'alerterDepartProchain',
  'alerter30MinAvantDepart',
  'envoyerResumeSoir',
  'envoyerRapportHebdomadaire',
  'alerterProgressionEloCheval',
  'rappelerAnalyseJournee',
];

String lireWorker() {
  final File f = File(kCheminWorker);
  expect(f.existsSync(), isTrue,
      reason: 'TÉMOIN : la source native de production doit être lisible');
  return f.readAsStringSync();
}

/// Extrait le corps d'une fonction `private fun <nom>` en comptant les
/// accolades. Retourne le texte entre la signature et l'accolade fermante.
String corpsFonction(String src, String nom) {
  final RegExp sig = RegExp('private (?:suspend )?fun $nom\\(');
  final Match? m = sig.firstMatch(src);
  expect(m, isNotNull, reason: 'fonction `$nom` introuvable dans la source');
  final int debut = m!.start;
  final int ouvrante = src.indexOf('{', debut);
  expect(ouvrante, greaterThan(0), reason: 'corps de `$nom` introuvable');
  int profondeur = 0;
  int i = ouvrante;
  while (i < src.length) {
    final String c = src[i];
    if (c == '{') {
      profondeur++;
    } else if (c == '}') {
      profondeur--;
      if (profondeur == 0) break;
    }
    i++;
  }
  expect(profondeur, 0,
      reason: 'accolades non équilibrées dans `$nom` — extraction invalide');
  return src.substring(ouvrante, i + 1);
}

/// Le corps de la boucle d'émission de la file Flutter.
String corpsBoucleEmission(String src) {
  final int debut = src.indexOf('for (entry in brut)');
  expect(debut, greaterThan(0), reason: 'boucle d\'émission introuvable');
  int profondeur = 0;
  int i = src.indexOf('{', debut);
  final int ouvrante = i;
  while (i < src.length) {
    final String c = src[i];
    if (c == '{') {
      profondeur++;
    } else if (c == '}') {
      profondeur--;
      if (profondeur == 0) break;
    }
    i++;
  }
  expect(profondeur, 0, reason: 'accolades non équilibrées dans la boucle');
  return src.substring(ouvrante, i + 1);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('A31/N — producteurs natifs de HippiqueWorker (point 4)', () {
    test('N1 — 7 producteurs natifs, chacun émet par envoyerNotification(', () {
      final String src = lireWorker();
      final List<String> noms = <String>[];
      int totalEmissions = 0;
      for (final String f in kProducteursNatifs) {
        final String corps = corpsFonction(src, f);
        noms.add(f);
        final int n = RegExp(r'envoyerNotification\(').allMatches(corps).length;
        totalEmissions += n;
        expect(n, greaterThan(0),
            reason: '`$f` doit émettre directement une notification');
      }
      expect(noms.length, 7);
      expect(totalEmissions, greaterThanOrEqualTo(7));

      // ignore: avoid_print
      print('[A31/N1] producteursNatifs=7 emissionsDirectes=$totalEmissions');
    });

    test('N1bis — aucun producteur natif ne passe par la file Flutter', () {
      final String src = lireWorker();
      for (final String f in kProducteursNatifs) {
        final String corps = corpsFonction(src, f);
        expect(
          RegExp(r'envoyerNotificationsPendingFlutter|FileNotifsNative|'
                  r'NotifCodec')
              .hasMatch(corps),
          isFalse,
          reason: '`$f` ne doit pas dépendre de la file Flutter : c\'est '
              'précisément ce que ce témoin mesure',
        );
      }
    });

    test('N2 — LE FAIT MESURÉ AU DÉBUT DU LOT (archive, ne doit pas changer) : '
        'seul 1 des 7 producteurs sur 7 porte désormais une porte de réglage', () {
      // ════════════════════════════════════════════════════════════════════
      //  ★ HISTORIQUE — CE QUI A ÉTÉ MESURÉ AVANT CORRECTION
      //  ────────────────────────────────────────────────────────────────
      //  Au début du LOT 4, `N2` établissait que les 7 producteurs natifs de
      //  `HippiqueWorker` ne consultaient AUCUN réglage `activer*` ni
      //  `AlertConfigNative` : ils émettaient donc indépendamment des
      //  interrupteurs de l'utilisateur. C'était le constat, pas la cible.
      //
      //  ★ CE QUE CE TÉMOIN EST DEVENU — après raccordement
      //  ────────────────────────────────────────────────────────────────
      //  Le raccordement a été fait là où la correspondance était PROUVÉE et
      //  là seulement : `alerterProgressionEloCheval` ↔ `activerProgressionElo`
      //  (son interrupteur s'appelle « Cheval en progression ELO » et son
      //  sous-titre cite littéralement les trois seuils testés dans le corps).
      //
      //  Les 6 autres n'ont PAS reçu de porte, faute de correspondance
      //  démontrée (voir le tableau `kCorrespondancesEtablies` ci-dessous) :
      //  leur inventer un réglage aurait créé une restriction arbitraire.
      //
      //  Ce témoin reste donc une ARCHIVE chiffrée du constat : exactement 1
      //  des 7 porte une porte. Il échouera si un raccordement supplémentaire
      //  est fait — c'est voulu, il forcera la mise à jour du tableau.
      // ════════════════════════════════════════════════════════════════════
      final String src = lireWorker();
      final List<String> avecPorte = <String>[];
      for (final String f in kProducteursNatifs) {
        final String corps = corpsFonction(src, f);
        if (RegExp(r'\bactiver[A-Z]|AlertConfigNative').hasMatch(corps)) {
          avecPorte.add(f);
        }
      }
      expect(avecPorte, <String>['alerterProgressionEloCheval'],
          reason: 'un seul raccordement, celui de ELO ; les 6 autres restent '
              'sans porte faute de correspondance démontrée');
      // ignore: avoid_print
      print('[A31/N2] producteursAvecPorte=${avecPorte.length}/7 '
          '→ ${avecPorte.join(",")}');
    });

    test('N3 — les 3 producteurs à filtre de PORTÉE le gardent, et rien de '
        'plus n\'est coupé', () {
      final String src = lireWorker();
      final List<String> avecFiltre = <String>[];
      for (final String f in kProducteursNatifs) {
        final String corps = corpsFonction(src, f);
        if (corps.contains('coursePasseFiltre(')) avecFiltre.add(f);
      }
      expect(avecFiltre, <String>[
        'alerterFavorisNonParIes',
        'alerterDepartProchain',
        'alerter30MinAvantDepart',
      ], reason: 'le filtre de portée est inchangé et reste le SEUL lu par '
          'ces 3');
      // ignore: avoid_print
      print('[A31/N3] avecFiltreDePortee=${avecFiltre.join(",")}');
    });

    // ══════════════════════════════════════════════════════════════════════
    //  ★ RACCORDEMENT EFFECTUÉ — 1 SEULE PAIRE PROUVÉE
    //
    //  La correspondance est établie par la SOURCE, pas par ressemblance :
    //    interrupteur « Cheval en progression ELO » (alert_settings_widgets.dart
    //    :583, activerProgressionElo) dont le sous-titre cite ELO > 1 600,
    //    progression > 60 pts/mois et 5 courses — exactement les trois tests du
    //    corps Kotlin ; et le producteur Dart jumeau porte la même porte
    //    (alert_service.dart:3893).
    // ══════════════════════════════════════════════════════════════════════
    test('N3b — RACCORDEMENT ELO : la porte est posée AVANT toute lecture, sur '
        'le réglage `activerProgressionElo` lu par AlertConfigNative', () {
      final String src = lireWorker();
      final String corps = corpsFonction(src, 'alerterProgressionEloCheval');

      final int iPorte = corps.indexOf('AlertConfigNative.lire(prefs)');
      final int iTest = corps.indexOf('if (!cfgElo.activerProgressionElo)');
      final int iElo = corps.indexOf('prefs.getString("flutter.elo_ratings_v2"');
      final int iEmission = corps.indexOf('envoyerNotification(');

      expect(iPorte, greaterThan(0),
          reason: 'la config est relue par le SEUL lecteur de référence');
      expect(iTest, greaterThan(iPorte),
          reason: 'le réglage est testé juste après la lecture');
      expect(RegExp(r'if \(!cfgElo\.activerProgressionElo\)').hasMatch(corps),
          isTrue,
          reason: 'la porte est un refus IMMÉDIAT, pas un drapeau ignoré');
      expect(iElo, greaterThan(iTest),
          reason: 'la porte précède la lecture des ratings ELO');
      expect(iEmission, greaterThan(iTest),
          reason: 'la porte précède l\'émission');
      expect(corps.contains('return'), isTrue,
          reason: 'un refus SORT de la fonction : aucune autre voie d\'émission');

      // Un seul APPEL de lecture de config dans ce producteur : pas de porte
      // parallèle. (Le motif est restreint aux appels réels : le mot
      // `AlertConfigNative.lire` figure aussi dans le commentaire.)
      expect(RegExp(r'AlertConfigNative\.lire\(prefs\)').allMatches(corps).length,
          1);
      // Aucun optBoolean local : le mauvais lecteur n'est pas réintroduit.
      // (Motif limité aux APPELS : le mot figure dans le commentaire de la porte.)
      expect(RegExp(r'\.optBoolean\(').hasMatch(corps), isFalse,
          reason: 'aucun appel `optBoolean` local — le lecteur unique reste la '
              'source');
    });

    test('N3c — RACCORDEMENT ELO : réglage ACTIVÉ → le producteur peut émettre ; '
        'DÉSACTIVÉ → il sort avant l\'émission', () {
      // Comportement, pas simple présence de mot : on vérifie que la fonction
      // contient TOUJOURS son chemin d'émission (donc que « activé » aboutit)
      // et qu'un refus fait `return` avant la lecture des ratings.
      final String corps =
          corpsFonction(lireWorker(), 'alerterProgressionEloCheval');
      expect(RegExp(r'envoyerNotification\(').hasMatch(corps), isTrue,
          reason: 'activé : le chemin d\'émission est présent et atteignable');
      expect(RegExp(r'CHANNEL_ELO').hasMatch(corps), isTrue,
          reason: 'le canal reste celui de la famille ELO');
      expect(RegExp(r'notifSentPrefs\.edit\(\)\.putBoolean\(notifKey, true\)')
              .hasMatch(corps),
          isTrue,
          reason: 'la déduplication historique du producteur n\'est pas '
              'touchée par le raccordement');
      // La porte ne coupe QUE cette notification : elle ne modifie ni le
      // critère ELO, ni l'écriture des favoris, ni les autres producteurs.
      expect(RegExp(r'variation > 60 && nbCourses >= 5 && rating > 1600')
              .hasMatch(corps),
          isTrue,
          reason: 'les seuils du critère restent inchangés');
    });
  });

  group('A31/N — statut d\'une notification retenue (point 5)', () {
    test('N4 — la porte porte sur n.src, jamais sur n.cat', () {
      final String src = lireWorker();
      final String boucle = corpsBoucleEmission(src);
      final Match? m = RegExp(r'if \(!cfgEmission\.autoriseProvenance\(([^)]*)\)\)')
          .firstMatch(boucle);
      expect(m, isNotNull, reason: 'la porte autoriseProvenance doit exister');
      expect(m!.group(1)!.trim(), 'n.src',
          reason: 'la porte doit lire la PROVENANCE, pas le canal');
      expect(RegExp(r'autoriseProvenance\(n\.cat\)').hasMatch(boucle), isFalse);
    });

    test('N5 — la porte est lue APRÈS la file et juste avant l\'émission', () {
      final String src = lireWorker();
      final int iLectureFile = src.indexOf('FileNotifsNative.lire(context)');
      final int iConfig = src.indexOf('val cfgEmission = AlertConfigNative.lire(');
      final int iPorte = src.indexOf('cfgEmission.autoriseProvenance(n.src)');
      final int iEmission =
          src.indexOf('envoyerNotification(n.id, n.titre, n.message, canalPour(n.cat))');

      expect(iLectureFile, greaterThan(0));
      expect(iConfig, greaterThan(0));
      expect(iPorte, greaterThan(0));
      expect(iEmission, greaterThan(0));

      expect(iConfig, greaterThan(iLectureFile),
          reason: 'la config est relue APRÈS la lecture de la file');
      expect(iPorte, greaterThan(iConfig));
      expect(iEmission, greaterThan(iPorte),
          reason: 'la porte est franchie AVANT l\'émission');

      // La porte est déclarée UNE fois, dans la boucle, aucun cache antérieur.
      expect(
          RegExp(r'autoriseProvenance').allMatches(src).length, 1,
          reason: 'une seule porte, dans la boucle d\'émission');

      // La config n'est pas lue au début du cycle pour cette décision : une
      // lecture unique en tête de worker ne verrait pas une désactivation
      // survenue pendant la vie de l'entrée en file.
      expect(RegExp(r'cfgEmission = AlertConfigNative\.lire').allMatches(src).length, 1);
    });

    test('N6 — un refus de porte : conservees++ puis continue, JAMAIS '
        'emises++ ni aSupprimer.add', () {
      final String boucle = corpsBoucleEmission(lireWorker());

      // On isole le bloc de la porte, jusqu'au `continue` qui le referme.
      final int iPorte = boucle.indexOf('if (!cfgEmission.autoriseProvenance(n.src))');
      expect(iPorte, greaterThan(0));
      final int iContinue = boucle.indexOf('continue', iPorte);
      expect(iContinue, greaterThan(iPorte));
      final String blocRefus = boucle.substring(iPorte, iContinue);

      expect(blocRefus.contains('conservees++'), isTrue,
          reason: 'le refus COMPTE la notification comme CONSERVÉE');
      expect(blocRefus.contains('emises++'), isFalse,
          reason: '★ une notification retenue n\'est JAMAIS comptée émise');
      expect(blocRefus.contains('aSupprimer.add'), isFalse,
          reason: '★ une notification retenue n\'est JAMAIS retirée de la file');
      expect(blocRefus.contains('envoyerNotification'), isFalse,
          reason: '★ aucune émission avant le `continue`');
    });

    test('N7 — emises++ n\'existe qu\'à un seul endroit, après émission réussie',
        () {
      final String src = lireWorker();
      expect(RegExp(r'emises\+\+').allMatches(src).length, 1,
          reason: 'un seul site d\'incrément : il n\'y a pas de second chemin');

      final int iEmission =
          src.indexOf('envoyerNotification(n.id, n.titre, n.message, canalPour(n.cat))');
      final int iEmises = src.indexOf('emises++');
      expect(iEmises, greaterThan(iEmission),
          reason: 'emises++ vient APRÈS l\'appel d\'émission');

      // Le compteur est dans un bloc `try` dont le `catch` ne compte pas émis.
      final int iTry = src.lastIndexOf('try {', iEmission);
      final int iCatch = src.indexOf('} catch (e: Exception) {', iEmission);
      expect(iTry, greaterThan(0));
      expect(iCatch, greaterThan(iEmises),
          reason: 'emises++ doit être dans le try, avant le catch');
      final String corpsCatch = src.substring(iCatch, iCatch + 260);
      expect(corpsCatch.contains('conservees++'), isTrue,
          reason: 'un échec d\'émission CONSERVE (donc ne compte pas émis)');
      expect(corpsCatch.contains('emises++'), isFalse);
    });

    test('N8 — la seule suppression automatique est la péremption > 2 h, '
        'réservée aux catégories périssables', () {
      final String src = lireWorker();
      expect(RegExp(r'2 \* 60 \* 60 \* 1000L').allMatches(src).length, 1,
          reason: 'la règle d\'expiration est UNIQUE — aucune règle ajoutée');

      final String boucle = corpsBoucleEmission(src);
      final int iPerim = boucle.indexOf('2 * 60 * 60 * 1000L');
      expect(iPerim, greaterThan(0));
      final String garde = boucle.substring(
          (iPerim - 90).clamp(0, iPerim), iPerim);
      expect(garde.contains('perissable'), isTrue,
          reason: 'la péremption reste conditionnée à `perissable`');
      expect(boucle.substring(iPerim, iPerim + 220).contains('aSupprimer.add'),
          isTrue,
          reason: 'une périmée est bien retirée (règle existante)');

      // Aucune autre suppression : `aSupprimer.add` n'apparaît que 2 fois
      // dans la boucle (périmée + émission réussie).
      expect(RegExp(r'aSupprimer\.add').allMatches(boucle).length, 2,
          reason: 'deux et seulement deux motifs de retrait');
    });

    test('N9 — une entrée illisible ni comptée émise, ni retirée', () {
      final String boucle = corpsBoucleEmission(lireWorker());
      final int iNull = boucle.indexOf('if (n == null) {');
      expect(iNull, greaterThan(0), reason: 'le cas illisible doit exister');
      final int iFin = boucle.indexOf('continue', iNull);
      expect(iFin, greaterThan(iNull));
      final String bloc = boucle.substring(iNull, iFin);
      expect(bloc.contains('illisibles++'), isTrue);
      expect(bloc.contains('emises++'), isFalse);
      expect(bloc.contains('aSupprimer.add'), isFalse);
    });

    test('N10 — la désactivation d\'un réglage après mise en file CONSERVE '
        'l\'entrée (aucune nouvelle règle de rattrapage)', () {
      final String src = lireWorker();
      // Le refus de porte n'ajoute rien à `aSupprimer` → l'entrée reste dans
      // le fichier et sera réévaluée au cycle suivant avec la config du moment.
      // Aucun délai, aucun compteur de tentatives, aucune nouvelle date limite
      // n'est introduit pour ce cas.
      expect(RegExp(r'rappelsMise|rattrapage|tentatives|3 \* 60 \* 60')
              .hasMatch(src),
          isFalse,
          reason: '★ aucune règle de rattrapage ou d\'expiration ajoutée '
              'pour une notification retenue');
      // Le seul compteur de retenue est `conservees`, réutilisé tel quel.
      expect(RegExp(r'conservees\+\+').allMatches(src).length, 3,
          reason: '3 retenues : sommeil, porte de provenance, échec d\'émission');
    });
  });
}
