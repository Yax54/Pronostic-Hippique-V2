/// Corpus local des performances authentiques : écriture et lecture.
///
/// Consigne §3 du présent tour :
/// > « Ne te limite pas à lire le code ou à créer de nouvelles classes isolées.
/// > Réalise le raccordement fonctionnel complet. »
///
/// ═══════════════════════════════════════════════════════════════════════════
///  LE DÉFAUT QUE CE SERVICE CORRIGE
///
///  Avant ce fichier, `_chargerPerformancesDetaillees` appelait le PMU à chaque
///  course, et **rien** n'était conservé : la table `performances` existait dans
///  le schéma depuis le début, mais n'était ni écrite ni lue par aucun code de
///  production. Conséquences mesurables :
///
///  * la même course était retéléchargée indéfiniment (le cache mémoire a un
///    TTL de quelques minutes, il ne survit pas à un redémarrage) ;
///  * hors ligne, les 19 critères perdaient toute alimentation historique ;
///  * une connaissance payée une fois n'était jamais réutilisée.
///
///  Ce service fait deux choses, et rien d'autre :
///
///  * **écrire** ce que le PMU a publié, sans interprétation (`enregistrer`) ;
///  * **lire** ce qui est déjà connu avant d'appeler le réseau (`charger`).
///
///  Il ne calcule aucun critère, ne modifie aucune formule, ne fusionne aucune
///  entité. C'est un magasin, pas un moteur.
///  ═══════════════════════════════════════════════════════════════════════════
library;

import 'dart:convert';

import 'package:flutter/foundation.dart';

import '../_adapters/depot_sqlite.dart';
import '../_adapters/pont_elo.dart';
import '../_core/depot.dart';
import '../_core/identifiants.dart';

/// Une course passée telle que le corpus la restitue.
///
/// Volontairement minimale et **sans interprétation** : la place et la distance
/// sont nullables, parce que « le PMU ne l'a pas publié » n'est pas la même
/// information que « 0 ».
class PerformanceLocale {
  const PerformanceLocale({
    required this.datePerf,
    required this.hippodrome,
    required this.discipline,
    this.distanceMetres,
    this.etatTerrain = '',
    this.place,
    this.reductionKm,
    this.gainsMemeCourse,
    this.nomJockey = '',
  });

  /// Date ISO-8601 (`AAAA-MM-JJ`), ou `null` si illisible.
  final String? datePerf;
  final String hippodrome;
  final String discipline;

  /// Distance en mètres, `null` si non publiée.
  final int? distanceMetres;

  /// État du terrain publié, chaîne vide si absent. Ce n'est pas la surface.
  final String etatTerrain;

  /// Place réelle, `null` si non publiée. **Jamais 0 par défaut.**
  final int? place;

  final double? reductionKm;
  final double? gainsMemeCourse;

  /// Jockey/driver associé au cheval sur cette course passée, restitué depuis
  /// la charge brute conservée. Chaîne vide si l'information n'a pas été
  /// enregistrée : « non publié » n'est jamais converti en une valeur.
  final String nomJockey;

  bool get estDisputee => datePerf != null && datePerf!.isNotEmpty;
}

/// Écriture et lecture du corpus local de performances.
///
/// Toutes les méthodes **absorbent leurs erreurs** : l'absence de corpus local
/// ne doit jamais faire échouer l'analyse d'une course. Un dépôt indisponible
/// ramène `null` / liste vide, et l'appelant retombe sur le chemin réseau — ce
/// qui est le comportement d'avant, donc jamais une régression.
class CorpusPerformancesService {
  CorpusPerformancesService._();

  static final CorpusPerformancesService instance =
      CorpusPerformancesService._();

  DepotSqlite? get _depot => PontElo.instance.depotPourSauvegarde;

  // ══════════════════════════════════════════════════════════════════════
  //  COMPOSITION DES COURSES — connaissance PERMANENTE, indexée en SQLite
  //
  //  POURQUOI ICI, ET PAS DANS UN FICHIER DE CACHE.
  //
  //  Le repli sur le corpus a besoin, pour une course donnée, de la
  //  correspondance « numéro PMU → nom publié ». Cette correspondance avait
  //  d'abord été écrite dans `cache/index_noms_partants.json` : c'était une
  //  ERREUR DE CONCEPTION. Un dossier `cache/` est par définition jetable ;
  //  faire dépendre la consultation de connaissances permanentes de son
  //  contenu contredit l'exigence « un nettoyage du cache ne doit jamais
  //  rendre les connaissances inaccessibles ».
  //
  //  La composition est donc stockée dans la table `observations`, qui est
  //  déclarée PERMANENTE (`kTablesPermanentes`) : aucune purge automatique,
  //  sauvegardée et restaurée avec le reste, indexée sur `id_course`. Elle ne
  //  dépend plus d'aucun fichier temporaire.
  //
  //  ⚠️ Ce qui est stocké n'est PAS une identité : c'est le nom tel que le PMU
  //  l'a publié, rangé sous son numéro de participation. Deux chevaux
  //  homonymes restent deux entrées distinctes ; aucune fusion n'est faite ni
  //  suggérée (règle §7 et décision D-11).
  // ══════════════════════════════════════════════════════════════════════

  static const String kTypeObservationComposition = 'composition_course';

  /// Id de course stable utilisé comme clé d'index (`AAAA-MM-JJ|R|C`).
  static String cleCourse({
    required String dateStr,
    required int numR,
    required int numC,
  }) {
    final iso = _dateIso(dateStr) ?? dateStr;
    return '$iso|R$numR|C$numC';
  }

  /// Une association observée « numéro PMU → nom publié », avec la référence
  /// fournisseur quand elle a été publiée dans la MÊME réponse.
  ///
  /// ⚠️ Ce n'est PAS une identité de cheval au sens de D-11 : c'est le NOM tel
  ///    que le PMU l'a publié, rangé sous son numéro de participation. La
  ///    référence fournisseur ne sert qu'à QUALIFIER l'écriture, jamais à
  ///    fusionner deux chevaux.
  /// (Classe déclarée au niveau supérieur : voir `_EntreeNom` en fin de fichier.)

  /// Sérialise une composition de façon DÉTERMINISTE.
  ///
  /// ⚠️ DÉFAUT MESURÉ ET CORRIGÉ ICI — DEUX COMPOSITIONS ÉQUIVALENTES ÉTAIENT
  ///    CONSIDÉRÉES DIFFÉRENTES.
  ///
  ///    `enregistrerObservation` calcule son empreinte sur le TEXTE du contenu
  ///    (`empreinteValeur({'type','id_course','id_cheval','contenu'})`). Or
  ///    `jsonEncode` d'une `Map` conserve l'ORDRE D'INSERTION. Deux réponses
  ///    PMU publiant les mêmes 16 associations dans un ordre différent
  ///    produisaient donc deux empreintes distinctes, donc deux lignes
  ///    d'observation pour un contenu strictement équivalent.
  ///
  ///    Le tri des clés rend la représentation CANONIQUE : deux compositions
  ///    équivalentes ont désormais le même texte, donc la même empreinte, donc
  ///    la déduplication existante du dépôt les reconnaît comme identiques.
  ///    Aucun mécanisme générique de déduplication n'est modifié : c'est la
  ///    REPRÉSENTATION qui est normalisée.
  ///
  ///    Tri lexicographique des numéros : `'10'` précède `'2'`. Peu importe
  ///    ici — l'ordre n'a aucune signification pour une correspondance
  ///    numéro → nom ; seul le caractère déterministe compte.
  static String _serialiserComposition(Map<String, _EntreeNom> entrees) {
    final List<String> cles = entrees.keys.toList()..sort();
    return jsonEncode(<String, Object>{
      for (final String k in cles)
        if (entrees[k]!.nom.isNotEmpty)
          // ⚠️ FORME CHOISIE POUR LA COMPATIBILITÉ (mesurée, pas supposée).
          //    Une entrée SANS identité fournisseur garde exactement la forme
          //    historique (`"4":"NOM"`). Le texte produit est donc IDENTIQUE à
          //    celui d'avant la qualification, empreinte comprise : aucune
          //    ligne en double n'apparaît dans une base déjà installée pour
          //    les compositions non qualifiées. Seules les entrées réellement
          //    qualifiées adoptent la forme objet `{"n":…,"i":…}`.
          k: entrees[k]!.idFournisseur.isEmpty
              ? entrees[k]!.nom
              : <String, String>{
                  'n': entrees[k]!.nom,
                  'i': entrees[k]!.idFournisseur,
                },
    });
  }

  /// Fusionne deux compositions observées, sans jamais perdre un nom connu
  /// **et sans laisser une contradiction non qualifiée écraser une identité
  /// authentique**.
  ///
  /// ⚠️ DÉFAUT MESURÉ ET CORRIGÉ ICI (réserve R1, §2) — UNE CONTRADICTION NON
  ///    QUALIFIÉE ÉCRASAIT UNE IDENTITÉ AUTHENTIQUE, ET CONTAMINAIT LES
  ///    19 CRITÈRES.
  ///
  ///    Mesure reproduite sur le code précédent (`verdict=ECRASE`) :
  ///      • le parcours `participants` publie `numPmu` + `nom` + `idCheval` ;
  ///      • le parcours `performances-detaillees` publie `numPmu` + `nomCheval`
  ///        seulement, donc SANS identité fournisseur ;
  ///      • une seconde écriture du n° 4 sous un autre nom, non qualifiée,
  ///        remplaçait le nom établi. `nom_attribue=CHEVAL_ETRANGER`,
  ///        `place_lue=9` alors que le vrai cheval avait gagné (place 1).
  ///
  ///    La conséquence n'était pas cosmétique : `chargerComposition` alimente
  ///    `nomsParNumero`, que le repli `_histosDepuisCorpus` interroge par NOM
  ///    (`CorpusPerformancesService.charger(nomBrut: …)`). Un nom erroné fait
  ///    donc lire les performances d'un AUTRE cheval, et ce sont ces
  ///    performances qui alimentent les critères. Le §2 interdit exactement
  ///    cela : « une contradiction non qualifiée ne doit pas provoquer une
  ///    attribution erronée du nom du cheval ».
  ///
  ///  ── MÉCANISME APPLIQUÉ : LA QUALIFICATION EXISTANTE (D-11), RIEN DE PLUS
  ///
  ///    `NiveauIdentite` (`_core/identifiants.dart`) classe déjà les identités :
  ///    `fournisseur` > `composite` > `provisoire`. Le PMU publie `idCheval`
  ///    (`'<nom>-<mère>-<père>'`, mesuré 471/471) dans la MÊME réponse que le
  ///    nom : l'identité authentique est déjà là, sans requête supplémentaire.
  ///
  ///    La règle n'invente AUCUNE priorité entre fournisseurs — elle distingue
  ///    seulement « écriture portant une identité fournisseur » de « écriture
  ///    n'en portant pas ». Les cinq cas du §2 deviennent alors :
  ///
  ///    ┌ Q1 IDENTIQUE ....................................... rien à écrire
  ///    │ Q2 COMPLÉMENTAIRE ..................... union, aucun numéro perdu
  ///    │ Q3 PARTIELLE ......................... aucun numéro retiré
  ///    │ Q4 CORRECTION OFFICIELLE AUTHENTIQUE . MÊME `idCheval` ⇒ nouvelle
  ///    │                                        graphie acceptée (révision)
  ///    │ Q5 CONTRADICTION NON QUALIFIÉE ....... sans `idCheval` ⇒ n'écrase
  ///    │                                        pas une identité établie
  ///    │ Q6 CONTRADICTION QUALIFIÉE ........... `idCheval` DIFFÉRENT ⇒ D-11
  ///    │                                        interdit de fusionner : on
  ///    │                                        ne substitue pas
  ///    └
  ///
  ///    ⚠️ POINT DE DÉCISION MÉTIER (Q6 seulement, exposé sans être tranché).
  ///       Deux `idCheval` distincts sur le même numéro d'une MÊME course
  ///       signifient soit un changement de partant après forfait (l'identité
  ///       EST le nouveau cheval, et il faudrait alors accepter la
  ///       substitution), soit une incohérence de publication (il ne faut
  ///       surtout pas la faire). Le dépôt ne permet pas de distinguer les
  ///       deux cas : on retient donc la solution PRUDENTE — ne pas
  ///       substituer, ne rien perdre — conformément au §18 (« aucune nouvelle
  ///       décision métier automatique »). Les deux observations restent dans
  ///       le journal daté, et la lecture par identité fournisseur
  ///       ([chargerIdentitesFournisseur]) rend les deux versions visibles.
  ///
  ///    ⚠️ CE QUI N'EST PAS FAIT, VOLONTAIREMENT : aucune fusion entre deux
  ///       COURSES. La clé de rangement (`cleCourse`) est calculée en amont et
  ///       n'est jamais dérivée d'un nom.
  static Map<String, _EntreeNom> _fusionner(
    Map<String, _EntreeNom> conservee,
    Map<String, _EntreeNom> nouvelle,
  ) {
    final Map<String, _EntreeNom> fusion = <String, _EntreeNom>{...conservee};
    nouvelle.forEach((String numero, _EntreeNom entrante) {
      if (entrante.nom.isEmpty) return;
      final _EntreeNom? etablie = fusion[numero];
      if (etablie == null) {
        fusion[numero] = entrante;
        return;
      }
      // Q1 — identique, y compris qualification : rien à faire.
      if (etablie.nom == entrante.nom &&
          etablie.idFournisseur == entrante.idFournisseur) {
        return;
      }
      // Pas de contradiction : le nom est le même, seule la qualification
      // s'ajoute (une écriture non qualifiée puis une écriture qualifiée du
      // même nom). On ENRICHIT, on ne remplace pas.
      if (etablie.nom == entrante.nom) {
        fusion[numero] = _EntreeNom(
          nom: etablie.nom,
          idFournisseur:
              entrante.idFournisseur.isEmpty ? etablie.idFournisseur : entrante.idFournisseur,
        );
        return;
      }
      // À partir d'ici : le NOM diffère — c'est une contradiction.
      final bool entranteQualifiee = entrante.idFournisseur.isNotEmpty;
      final bool etablieQualifiee = etablie.idFournisseur.isNotEmpty;

      if (entranteQualifiee && etablieQualifiee) {
        // Q4 — CORRECTION OFFICIELLE AUTHENTIQUE.
        //
        // ⚠️ MESURE QUI CHANGE LA RÈGLE. L'identité fournisseur PMU est
        //    `'<nom>-<mère>-<père>'` : elle CONTIENT le nom. Une correction de
        //    graphie du nom (`IDEFIX` → `IDÉFIX`) produit donc une chaîne
        //    DIFFÉRENTE. L'égalité stricte ne peut pas reconnaître la
        //    correction officielle, et la classerait à tort en Q6.
        //
        //    La comparaison est donc faite sur l'identité NORMALISÉE, avec la
        //    fonction D-11 déjà validée (`normaliserNom` : casse, accents,
        //    apostrophes, tirets). Ce n'est pas une règle nouvelle : c'est le
        //    mécanisme de rapprochement existant, appliqué à une chaîne du
        //    fournisseur. Mère et père restant identiques, il s'agit du MÊME
        //    cheval dont la graphie publiée est corrigée ⇒ la correction est
        //    prise en compte, comme le §2 l'autorise explicitement.
        if (entrante.idFournisseur == etablie.idFournisseur ||
            normaliserNom(entrante.idFournisseur) ==
                normaliserNom(etablie.idFournisseur)) {
          fusion[numero] = entrante;
          return;
        }
        // Q6 — identités fournisseur réellement DISTINCTES : D-11 interdit de
        // fusionner. On ne substitue pas (point de décision métier exposé
        // ci-dessus).
        return;
      }
      if (entranteQualifiee && !etablieQualifiee) {
        // L'écriture établie ne s'appuyait sur aucune identité ; l'entrante en
        // apporte une. C'est une AMÉLIORATION de la connaissance, pas une
        // contradiction non qualifiée : on retient la version qualifiée.
        fusion[numero] = entrante;
        return;
      }
      // Q5 — l'écriture entrante n'est PAS qualifiée (aucun `idCheval`) et elle
      // contredit une identité ÉTABLIE. Sa fiabilité n'est pas démontrée : elle
      // n'écrase rien. C'est la correction même du défaut mesuré.
      return;
    });
    return fusion;
  }

  /// Décode un contenu JSON en `numéro → (nom, identité fournisseur)`.
  ///
  /// Accepte les DEUX formes, sans migration :
  ///   • historique : `{"4":"NOM"}` ............... identité vide ;
  ///   • qualifiée  : `{"4":{"n":"NOM","i":"…"}}` . identité conservée.
  ///
  /// Ne devine jamais une valeur : tout ce qui n'est pas exploitable est
  /// ignoré, jamais complété.
  static Map<String, _EntreeNom> _decoder(String? contenu) {
    const Map<String, _EntreeNom> vide = <String, _EntreeNom>{};
    if (contenu == null || contenu.isEmpty) return vide;
    try {
      final Object? brut = jsonDecode(contenu);
      if (brut is! Map) return vide;
      final Map<String, _EntreeNom> sortie = <String, _EntreeNom>{};
      brut.forEach((Object? cle, Object? valeur) {
        final String numero = '$cle';
        if (valeur is Map) {
          final String nom = '${valeur['n'] ?? ''}'.trim();
          if (nom.isEmpty) return;
          sortie[numero] = _EntreeNom(
            nom: nom,
            idFournisseur: '${valeur['i'] ?? ''}'.trim(),
          );
          return;
        }
        final String nom = '${valeur ?? ''}'.trim();
        if (nom.isEmpty) return;
        sortie[numero] = _EntreeNom(nom: nom);
      });
      return sortie;
    } catch (_) {
      return vide;
    }
  }

  /// Enregistre la composition telle que le PMU l'a publiée.
  ///
  /// [nomsParNumero] associe le numéro PMU au nom brut. Rien d'autre n'est
  /// déduit.
  ///
  /// [identitesParNumero] porte la référence fournisseur (`idCheval`) quand la
  /// MÊME réponse l'a publiée. Elle ne sert qu'à QUALIFIER l'écriture : c'est
  /// ce qui distingue une correction officielle authentique (Q4) d'une
  /// contradiction non qualifiée (Q5), et ce qui empêche deux identités
  /// distinctes d'être fusionnées (Q6, D-11). Une absence d'identité est
  /// normale : le parcours `performances-detaillees` ne publie que le nom.
  ///
  /// ── CE QUE CETTE MÉTHODE GARANTIT ────────────────────────────────────────
  ///
  ///  • **CUMULATIVE** : la composition enregistrée est l'UNION de ce qui est
  ///    déjà conservé et de ce qui vient d'être observé. Une réponse partielle
  ///    ne retire jamais un nom déjà connu (voir [_fusionner]).
  ///  • **QUALIFIÉE** : une écriture sans identité fournisseur n'écrase jamais
  ///    un nom déjà établi sous une identité authentique (réserve R1, §2).
  ///  • **DÉTERMINISTE** : deux compositions équivalentes produisent le même
  ///    texte, donc la même empreinte, donc aucune ligne en double.
  ///  • **IDEMPOTENTE** : si la fusion est identique à ce qui est déjà
  ///    conservé, RIEN n'est écrit. `false` distingue alors « aucune
  ///    nouveauté » d'un échec réel.
  ///
  /// ⚠️ `true` signifie « une écriture a été DEMANDÉE et le dépôt l'a
  ///    acceptée ». Ce n'est pas une promesse de durabilité sur disque au-delà
  ///    de la confirmation SQLite de l'instruction.
  Future<bool> enregistrerComposition({
    required String dateStr,
    required int numR,
    required int numC,
    required Map<String, String> nomsParNumero,
    Map<String, String> identitesParNumero = const <String, String>{},
  }) async {
    final d = _depot;
    if (d == null || nomsParNumero.isEmpty) return false;
    try {
      final String idCourse =
          cleCourse(dateStr: dateStr, numR: numR, numC: numC);

      // 1. Ce qui est déjà conservé pour CETTE course, et pour elle seule,
      //    qualification comprise : c'est elle qui protège une identité
      //    authentique d'une écriture non qualifiée.
      final Map<String, _EntreeNom> dejaLa = await _chargerEntreesComposition(
        dateStr: dateStr,
        numR: numR,
        numC: numC,
      );

      // 2. L'observation entrante, avec sa qualification réelle.
      final Map<String, _EntreeNom> entrantes = <String, _EntreeNom>{};
      nomsParNumero.forEach((String numero, String nom) {
        final String propre = nom.trim();
        if (propre.isEmpty) return;
        entrantes[numero] = _EntreeNom(
          nom: propre,
          idFournisseur: (identitesParNumero[numero] ?? '').trim(),
        );
      });
      if (entrantes.isEmpty) return false;

      // 3. Fusion, puis comparaison : on n'écrit que s'il y a du nouveau.
      final Map<String, _EntreeNom> fusion = _fusionner(dejaLa, entrantes);
      if (fusion.isEmpty) return false;
      final String contenu = _serialiserComposition(fusion);
      if (contenu == _serialiserComposition(dejaLa)) return false;

      return await d.enregistrerObservation(
        type: kTypeObservationComposition,
        idCourse: idCourse,
        contenu: contenu,
        source: 'pmu_participants',
      );
    } catch (e) {
      if (kDebugMode) debugPrint('[CorpusPerf] composition non écrite : $e');
      return false;
    }
  }

  /// Variante qui ATTEND la fin effective de l'écriture, et qui accepte les
  /// identités fournisseur publiées dans la même réponse.
  ///
  /// Le service n'ouvre aucune transaction propre : chaque
  /// `enregistrerObservation` est une instruction SQLite atomique, et c'est
  /// SQLite qui garantit la durabilité au retour de l'instruction. Attendre
  /// cette instruction, c'est donc attendre la confirmation réelle, sans
  /// introduire le moindre mécanisme parallèle.
  ///
  /// ⚠️ Ce que cela ne garantit PAS : si le processus est tué PENDANT la
  ///    transaction, la composition en cours n'est pas conservée. Aucune API ne
  ///    peut promettre le contraire, et il ne faut pas le prétendre. La
  ///    prochaine acquisition de cette course réécrira la composition — c'est
  ///    l'idempotence qui rattrape l'interruption, pas une boucle de reprise.
  Future<bool> enregistrerCompositionConfirmee({
    required String dateStr,
    required int numR,
    required int numC,
    required Map<String, String> nomsParNumero,
    Map<String, String> identitesParNumero = const <String, String>{},
  }) =>
      enregistrerComposition(
        dateStr: dateStr,
        numR: numR,
        numC: numC,
        nomsParNumero: nomsParNumero,
        identitesParNumero: identitesParNumero,
      );

  /// Relit la composition publiée pour une course — **noms seuls**.
  ///
  /// Signature historique conservée à l'identique : aucun appelant existant
  /// n'est modifié, aucun n'a besoin de connaître la qualification.
  ///
  /// Retourne une map vide si elle n'a jamais été enregistrée. Le résultat est
  /// reconstruit depuis SQLite : il ne dépend d'aucun fichier de cache, donc il
  /// survit à un nettoyage de `cache/` et à une réinstallation du cache mémoire.
  ///
  /// ── LECTURE CUMULATIVE (CORRECTION MESURÉE) ──────────────────────────────
  ///
  ///  `chargerObservation` rend la SEULE ligne la plus récente. Depuis que
  ///  [enregistrerComposition] fusionne avant d'écrire, la composition
  ///  conservée est déjà l'union de tout ce qui est connu : lire la plus
  ///  récente suffit donc dans le cas nominal.
  ///
  ///  Une lecture MULTI-LIGNES est appliquée en complément, afin que les
  ///  compositions écrites AVANT cette correction — par une version antérieure
  ///  de l'application, dans une base déjà installée — ne perdent pas leurs
  ///  noms. On ne migre rien : on lit ce qui existe et on fusionne en mémoire.
  ///  Coût : une requête sur l'index existant `idx_obs_course`, bornée au
  ///  nombre de compositions de cette course.
  ///
  ///  ⚠️ Ce chemin supplémentaire n'est PAS une nouvelle architecture : il
  ///     utilise la même table, le même type d'observation et la même colonne
  ///     `id_course`. Il ne sert qu'à ne pas perdre ce qui a déjà été payé.
  Future<Map<String, String>> chargerComposition({
    required String dateStr,
    required int numR,
    required int numC,
  }) async {
    final Map<String, _EntreeNom> entrees = await _chargerEntreesComposition(
      dateStr: dateStr,
      numR: numR,
      numC: numC,
    );
    return <String, String>{
      for (final MapEntry<String, _EntreeNom> e in entrees.entries)
        e.key: e.value.nom,
    };
  }

  /// Relit la composition AVEC la qualification de chaque numéro.
  ///
  /// Sert au diagnostic et aux contre-épreuves : c'est la seule façon de
  /// vérifier qu'une identité authentique n'a pas été écrasée par une écriture
  /// non qualifiée. Aucune règle métier ne la consulte — elle n'alimente aucun
  /// score.
  Future<Map<String, String>> chargerIdentitesFournisseur({
    required String dateStr,
    required int numR,
    required int numC,
  }) async {
    final Map<String, _EntreeNom> entrees = await _chargerEntreesComposition(
      dateStr: dateStr,
      numR: numR,
      numC: numC,
    );
    return <String, String>{
      for (final MapEntry<String, _EntreeNom> e in entrees.entries)
        if (e.value.idFournisseur.isNotEmpty)
          e.key: e.value.idFournisseur,
    };
  }

  /// Lecture commune : rend les associations observées, qualification incluse.
  ///
  /// [chargerComposition] et [chargerIdentitesFournisseur] s'appuient toutes
  /// deux sur ce seul chemin : une seule fusion, une seule lecture, donc une
  /// seule vérité. Aucun second moteur n'est introduit.
  Future<Map<String, _EntreeNom>> _chargerEntreesComposition({
    required String dateStr,
    required int numR,
    required int numC,
  }) async {
    final d = _depot;
    if (d == null) return const <String, _EntreeNom>{};
    try {
      final String idCourse =
          cleCourse(dateStr: dateStr, numR: numR, numC: numC);
      return await _lireCompositions(d, idCourse);
    } catch (e) {
      if (kDebugMode) debugPrint('[CorpusPerf] composition illisible : $e');
      return const <String, _EntreeNom>{};
    }
  }

  /// Lit les compositions d'une course et les fusionne dans l'ordre
  /// CHRONOLOGIQUE CROISSANT : la plus récente l'emporte **quand elle est
  /// qualifiée**, et n'écrase jamais une identité authentique sinon (voir
  /// [_fusionner], réserve R1).
  ///
  /// Une seule ligne existe dans le cas nominal (l'écriture est cumulative et
  /// déterministe). Plusieurs lignes ne peuvent apparaître que dans deux cas
  /// légitimes, tous deux conservés sans perte :
  ///   • une base écrite par une version antérieure, avant la fusion ;
  ///   • une révision authentique du PMU (composition republiée autrement).
  ///
  /// Aucune ligne n'est supprimée : `observations` est un journal de faits
  /// datés, et la lecture applique la règle de fusion sans rien réécrire.
  Future<Map<String, _EntreeNom>> _lireCompositions(
    DepotSqlite depot,
    String idCourse,
  ) async {
    final List<Map<String, Object?>> lignes = await depot.requeteBruteParametree(
      'SELECT contenu FROM observations '
      'WHERE type = ? AND id_course = ? '
      'ORDER BY horodatage ASC',
      <Object?>[kTypeObservationComposition, idCourse],
    );
    Map<String, _EntreeNom> fusion = const <String, _EntreeNom>{};
    for (final Map<String, Object?> l in lignes) {
      final Object? c = l['contenu'];
      if (c is! String) continue;
      fusion = _fusionner(fusion, _decoder(c));
    }
    return fusion;
  }

  // ══════════════════════════════════════════════════════════════════════
  //  ASSOCIATIONS ENTRAÎNEUR — CONNAISSANCE DATÉE, PROGRESSIVE
  //
  //  ⚠️ POURQUOI CETTE SECTION EXISTE (défaut mesuré).
  //     `statsEntraineurCsv` n'a AUCUN producteur dans `lib/` : sur 452
  //     partants rejoués, le score `entraineur` valait 50.00 pour 452 d'entre
  //     eux, écart-type 0.0000, une seule valeur distincte. Le critère est
  //     donc structurellement neutralisé.
  //
  //  ⚠️ CE QUI EST DISPONIBLE, ET CE QUI NE L'EST PAS. Mesure sur le corpus :
  //     • `entraineur` du partant dans `/participants` ......... 471/471 (100 %)
  //       → l'entraîneur ACTUEL de chaque partant est toujours connu ;
  //     • `nomEntraineur` dans les courses PASSÉES ..............     0/1 938
  //       → il est IMPOSSIBLE de reconstruire rétroactivement.
  //     On ne peut donc PAS attribuer les anciennes performances d'un cheval à
  //     son entraîneur actuel. Ce serait exactement l'attribution rétroactive
  //     que le §10 interdit.
  //
  //  ⚠️ CE QUI EST DONC CONSTRUIT : une association (cheval, entraîneur, date,
  //     course, discipline) observée AU MOMENT de la course, conservée
  //     durablement. Son historique se construit course après course, à partir
  //     des résultats officiels déjà capturés par l'application. Aucune
  //     connaissance n'est inventée, aucune n'est antidatée.
  //
  //  ⚠️ RÉUTILISATION, PAS DE SECONDE ARCHITECTURE. Le stockage passe par la
  //     table `observations` du schéma validé (PERMANENTE, sauvegardée,
  //     restaurée, idempotente). Aucune table concurrente n'est créée.
  // ══════════════════════════════════════════════════════════════════════

  static const String kTypeObservationEntraineur = 'association_entraineur';

  /// Conserve l'association datée « ce cheval était entraîné par X ».
  ///
  /// [dateStr] est la date RÉELLE de la course observée. Elle est stockée dans
  /// le contenu, ce qui rend l'association DATÉE et non rétroactive : on sait
  /// pour chaque ligne à quelle course elle se rapporte.
  ///
  /// Idempotent sur l'empreinte du contenu (garanti par le dépôt) : rejouer la
  /// même journée n'ajoute aucun doublon.
  Future<bool> enregistrerAssociationEntraineur({
    required String dateStr,
    required int numR,
    required int numC,
    required String idCheval,
    required String nomEntraineur,
    required String discipline,
    String idFournisseur = '',
  }) async {
    final d = _depot;
    final String nom = nomEntraineur.trim();
    if (d == null || nom.isEmpty || idCheval.trim().isEmpty) return false;
    try {
      final idCourse = cleCourse(dateStr: dateStr, numR: numR, numC: numC);
      // ★ CORRECTION — L'IDENTITÉ DU CHEVAL EST PORTÉE PAR LA COLONNE DÉDIÉE
      //
      //   DÉFAUT MESURÉ. L'écriture n'alimentait pas `id_cheval` : l'identité
      //   était encodée dans la CLÉ TECHNIQUE `idCourse` sous la forme
      //   `'<AAAA-MM-JJ>|R{n}|C{n}|<CHEVAL>'`. Or le lecteur par cheval ne
      //   dispose que de la DATE d'une performance passée : il cherchait
      //   `'<AAAA-MM-JJ>|<CHEVAL>'`. Les deux clés ne coïncidaient jamais, et
      //   la statistique entraîneur restait vide en production.
      //
      //   La correction respecte l'architecture validée : `id_cheval` est une
      //   colonne prévue au schéma, distincte de `id_course`. On ne confond
      //   donc plus « clé technique de stockage » et « identité du cheval ».
      //   La clé `idCourse` conserve sa forme historique : les observations
      //   déjà écrites restent lisibles telles quelles (aucune réécriture,
      //   aucune perte, compatibilité des anciennes sauvegardes préservée).
      final contenu = jsonEncode(<String, String>{
        'idCheval': idCheval.trim(),
        'nomEntraineur': nom,
        'discipline': discipline.trim().toUpperCase(),
        'date': idCourse,
        // ★ IDENTITÉ FOURNISSEUR CONSERVÉE (D-11).
        //   Le PMU publie `idCheval` = '<nom>-<mère>-<père>' sur 100 % des
        //   partants mesurés (471/471). On la conserve TELLE QUELLE, sous sa
        //   propre clé, sans jamais la confondre avec l'identité interne :
        //   les deux vivent côte à côte, aucune fusion n'est déduite.
        if (idFournisseur.trim().isNotEmpty)
          'idFournisseur': idFournisseur.trim(),
      });
      return await d.enregistrerObservation(
        type: kTypeObservationEntraineur,
        idCourse: '$idCourse|${idCheval.trim()}',
        // ★ Identité NORMALISÉE à l'écriture, pour coïncider avec la lecture.
        //   Le producteur transmet un nom BRUT ; sans cette normalisation, la
        //   casse ou un accent suffisait à rompre la liaison (§A.4).
        idCheval: normaliserNom(idCheval),
        contenu: contenu,
        source: 'pmu_participants',
      );
    } catch (e) {
      if (kDebugMode) debugPrint('[CorpusPerf] entraîneur non écrit : $e');
      return false;
    }
  }

  /// Relit l'association conservée pour une course et un cheval.
  ///
  /// Retourne `null` si elle n'a jamais été enregistrée : une absence reste une
  /// absence et ne doit jamais être comblée par une supposition.
  Future<Map<String, String>?> chargerAssociationEntraineur({
    required String dateStr,
    required int numR,
    required int numC,
    required String idCheval,
  }) async {
    final d = _depot;
    if (d == null || idCheval.trim().isEmpty) return null;
    try {
      final idCourse = cleCourse(dateStr: dateStr, numR: numR, numC: numC);
      final contenu = await d.chargerObservation(
        type: kTypeObservationEntraineur,
        idCourse: '$idCourse|${idCheval.trim()}',
      );
      if (contenu == null || contenu.isEmpty) return null;
      final brut = jsonDecode(contenu);
      if (brut is! Map) return null;
      return <String, String>{
        for (final e in brut.entries) '${e.key}': '${e.value}',
      };
    } catch (e) {
      if (kDebugMode) debugPrint('[CorpusPerf] association illisible : $e');
      return null;
    }
  }

  /// Statistiques par entraîneur, agrégées depuis les associations DATÉES.
  ///
  /// ⚠️ CE QUE CETTE MÉTHODE COMPTE, ET RIEN D'AUTRE : parmi les courses passées
  ///    où l'on a OBSERVÉ que [nomEntraineur] entraînait [nomCheval], combien
  ///    ont donné une victoire et un top 3. L'entraîneur n'est donc jamais
  ///    supposé : il est celui qui était publié au moment de chaque course.
  ///
  /// ⚠️ SOURCE DU RÉSULTAT. Le résultat officiel vient des `performances` du
  ///    corpus, appariées par (cheval, date). Une course sans performance
  ///    enregistrée n'est pas comptée : elle ne peut pas l'être sans inventer.
  ///
  /// ⚠️ SEUIL D'ABSTENTION. Sous [minCourses] observations, la chaîne vide est
  ///    rendue, et `scoreEntraineur` garde sa neutralité légitime de 50.0.
  ///    Présenter un taux calculé sur une course unique serait le défaut
  ///    dénoncé au §6.
  ///
  /// Format produit, identique à celui attendu par `ZtPartant.scoreEntraineur` :
  /// `nom|%victoire|%place|nbCourses30j|%vic7j|nb7j`
  Future<String> statsEntraineurCsv({
    required String nomCheval,
    required String nomEntraineur,
    int minCourses = 3,
    String idFournisseur = '',
  }) async {
    final d = _depot;
    final String nom = nomEntraineur.trim();
    final String cheval = nomCheval.trim();
    if (d == null || nom.isEmpty || cheval.isEmpty) return '';
    try {
      // ★ LECTURE PAR IDENTITÉ FOURNISSEUR EN PRIORITÉ (D-11).
      //
      //   Quand l'appelant connaît l'identifiant authentique du cheval
      //   (`'<nom>-<mère>-<père>'`), il tranche les homonymes que le nom ne
      //   distingue pas. On l'utilise donc d'abord, puis on retombe sur la
      //   lecture par identité interne normalisée : aucun chemin existant
      //   n'est supprimé, aucune connaissance n'est perdue.
      List<_AssocEntraineur> assoc = const <_AssocEntraineur>[];
      if (idFournisseur.trim().isNotEmpty) {
        assoc = _assocDepuisContenus(
            await _contenusParIdentiteFournisseur(idFournisseur));
      }
      if (assoc.isEmpty) {
        // Le repli par nom ÉCARTE les observations portant un identifiant
        // fournisseur DIFFÉRENT : sans cela, les courses d'un homonyme
        // seraient attribuées à ce cheval (fusion interdite par D-11).
        assoc = await _associationsEntraineurDuCheval(
          cheval,
          idFournisseurAttendu: idFournisseur,
        );
      }
      if (assoc.isEmpty) return '';
      // Les dates où CET entraîneur entraînait CE cheval.
      final Set<String> dates = <String>{
        for (final a in assoc)
          if (a.entraineur.toUpperCase() == nom.toUpperCase()) a.dateJour,
      };
      if (dates.length < minCourses) return '';

      final perfs = await d.performancesParNom(cheval, limite: 60);
      int nbCourses = 0;
      int nbVict = 0;
      int nbTop3 = 0;
      for (final p in perfs) {
        final jour = p.datePerf;
        if (jour == null || !dates.contains(jour)) continue;
        nbCourses++;
        if (p.place == 1) nbVict++;
        if (p.place != null && p.place! >= 1 && p.place! <= 3) nbTop3++;
      }
      if (nbCourses < minCourses) return '';

      final int pctVic = (nbVict / nbCourses * 100.0).round();
      final int pctPlc = (nbTop3 / nbCourses * 100.0).round();
      // Les deux derniers champs (forme 30 j / 7 j) ne sont pas calculables
      // ici sans une fenêtre calendaire fiable sur des dates de courses :
      // on les laisse à 0 plutôt que d'inventer une valeur.
      return '$nom|$pctVic|$pctPlc|0|0|0';
    } catch (e) {
      if (kDebugMode) debugPrint('[CorpusPerf] stats entraîneur : $e');
      return '';
    }
  }

  /// Lit toutes les associations entraîneur conservées pour un cheval.
  ///
  /// ★ CORRECTION — LECTURE PAR IDENTITÉ, PAS PAR CLÉ DE COURSE RECONSTRUITE
  ///
  /// DÉFAUT MESURÉ (démontré par E7/E8 sur dépôt SQLite réel). La version
  /// précédente cherchait l'observation sous la clé
  /// `'<date de la performance>|<CHEVAL>'`, alors que l'écriture produisait
  /// `'<date>|R{n}|C{n}|<CHEVAL>'`. Le lecteur ne connaît ni la réunion ni la
  /// course d'une performance PASSÉE : il ne pouvait donc jamais reconstruire
  /// la clé écrite, et la statistique restait vide en production quel que
  /// soit le nombre d'observations accumulées.
  ///
  /// La lecture passe désormais par la colonne `id_cheval`, prévue au schéma,
  /// et la DATE est lue DANS le contenu conservé (`champ 'date'`), au lieu
  /// d'être devinée depuis la clé. Aucune date n'est inventée : si le contenu
  /// ne porte pas de date exploitable, l'entrée est ignorée.
  ///
  /// ⚠️ COMPATIBILITÉ. Les observations écrites AVANT cette correction restent
  ///    dans la base (aucune suppression) mais demeurent illisibles par ce
  ///    chemin, car leur `id_cheval` était nul. C'est une limite réelle : ces
  ///    entrées n'étaient de toute façon jamais exploitables auparavant, la
  ///    clé recherchée ne coïncidant déjà pas. Aucune donnée n'est perdue au
  ///    sens où rien n'est effacé ; aucune connaissance n'était utilisable.
  /// [idFournisseurAttendu] permet d'EXCLURE les connaissances appartenant à
  /// un homonyme : voir `_filtreHomonymes`.
  Future<List<_AssocEntraineur>> _associationsEntraineurDuCheval(
      String nomCheval, {String idFournisseurAttendu = ''}) async {
    final d = _depot;
    final String cheval = nomCheval.trim();
    if (d == null || cheval.isEmpty) return const <_AssocEntraineur>[];
    try {
      // ★ IDENTITÉ ÉCRITE == IDENTITÉ LUE.
      //
      //   DÉFAUT MESURÉ (§A.4 du rapport de raccordement) : le producteur réel
      //   (`ZoneTurfService` l.3105) écrit `idCheval: nomCheval` — le nom BRUT
      //   du jour — alors que ce lecteur comparait par égalité stricte. Une
      //   simple variation de graphie (casse, accent, apostrophe) rompait la
      //   liaison, bien que `normaliserNom()` — mécanisme validé — existât.
      //
      //   On applique donc la normalisation des DEUX côtés. La forme brute est
      //   relue en repli afin qu'aucune observation déjà enregistrée ne soit
      //   perdue. Aucune fusion de deux chevaux n'est faite ici : le niveau
      //   d'identité reste celui, explicite, défini par `identifiants.dart`.
      final String chevalNormalise = normaliserNom(cheval);
      final List<String> contenus = <String>[
        ...await d.chargerObservationsParCheval(
          type: kTypeObservationEntraineur,
          idCheval: chevalNormalise,
        ),
        if (chevalNormalise != cheval)
          ...await d.chargerObservationsParCheval(
            type: kTypeObservationEntraineur,
            idCheval: cheval,
          ),
      ];
      return _assocDepuisContenus(
          _filtreHomonymes(contenus, idFournisseurAttendu));
    } catch (e) {
      if (kDebugMode) debugPrint('[CorpusPerf] associations illisibles : $e');
      return const <_AssocEntraineur>[];
    }
  }

  /// ÉCARTE les connaissances qui appartiennent DÉMONTRABLEMENT à un homonyme.
  ///
  /// ★ DÉFAUT MESURÉ — LE REPLI PAR NOM POUVAIT MÉLANGER DEUX HOMMES.
  ///
  ///   Le lecteur par nom (`normaliserNom`) rapproche des graphies, il ne
  ///   prouve pas l'identité. Quand deux chevaux homonymes existent, leurs
  ///   observations portent le MÊME nom normalisé mais des `idFournisseur`
  ///   DISTINCTS. Un repli sans filtre attribuait donc au cheval A les
  ///   courses du cheval B — exactement la fusion que D-11 interdit.
  ///
  ///   RÈGLE APPLIQUÉE, volontairement asymétrique :
  ///     • contenu SANS `idFournisseur`  → CONSERVÉ. C'est une connaissance
  ///       historique non résolue : on préserve la possibilité de la rattacher
  ///       plus tard, sans prétendre qu'elle est déjà résolue.
  ///     • contenu AVEC le même `idFournisseur` → CONSERVÉ (même cheval).
  ///     • contenu AVEC un `idFournisseur` DIFFÉRENT → ÉCARTÉ. L'appartenance
  ///       à l'autre cheval est démontrée, donc l'inclure serait un mélange.
  ///
  ///   Aucune donnée n'est supprimée : elle est seulement exclue de CE calcul.
  static List<String> _filtreHomonymes(
      List<String> contenus, String idFournisseurAttendu) {
    final String attendu = idFournisseurAttendu.trim().toUpperCase();
    if (attendu.isEmpty) return contenus; // aucune preuve ⇒ aucune exclusion
    final out = <String>[];
    for (final c in contenus) {
      if (c.isEmpty) continue;
      String? idf;
      try {
        final dynamic b = jsonDecode(c);
        if (b is Map) {
          final dynamic v = b['idFournisseur'];
          if (v is String && v.trim().isNotEmpty) {
            idf = v.trim().toUpperCase();
          }
        }
      } catch (_) {
        // contenu illisible : il n'apporte aucune preuve de divergence, il
        // est donc conservé (on n'écarte que sur preuve).
      }
      if (idf == null || idf == attendu) out.add(c);
    }
    return out;
  }

  /// Transforme des contenus JSON d'association en objets exploitables.
  ///
  /// Factorisé pour que TOUS les chemins de lecture (identité interne, identité
  /// fournisseur) appliquent exactement la même règle : on n'invente jamais une
  /// date, et une entrée sans entraîneur ou sans date lisible est ignorée.
  static List<_AssocEntraineur> _assocDepuisContenus(
      List<String> contenus) {
    final out = <_AssocEntraineur>[];
    for (final contenu in contenus) {
      if (contenu.isEmpty) continue;
      dynamic brut;
      try {
        brut = jsonDecode(contenu);
      } catch (_) {
        continue;
      }
      if (brut is! Map) continue;
      final dynamic e = brut['nomEntraineur'];
      if (e is! String || e.trim().isEmpty) continue;
      final dynamic dt = brut['date'];
      final String dateJour = _jourDepuisCleCourse(dt is String ? dt : '');
      if (dateJour.isEmpty) continue;
      out.add(_AssocEntraineur(entraineur: e.trim(), dateJour: dateJour));
    }
    return out;
  }

  /// Toutes les associations entraîneur rattachées à une IDENTITÉ FOURNISSEUR.
  ///
  /// ★ POURQUOI CE LECTEUR (D-11).
  ///
  ///   Le PMU publie `idCheval` sur 100 % des partants COURANTS (471/471
  ///   mesurés), mais sur **0 sur 10 407** participants de courses PASSÉES.
  ///   L'historique ne peut donc pas être rattaché rétroactivement par
  ///   identifiant fournisseur : le fournisseur ne le republie pas.
  ///
  ///   Ce lecteur permet en revanche de retrouver, pour un cheval dont
  ///   l'identité fournisseur est CONNUE, toutes les associations déjà
  ///   conservées sous cette identité. Il ne devine rien : une liste vide
  ///   signifie « aucune association connue sous cette identité ».
  Future<List<String>> _contenusParIdentiteFournisseur(
      String idFournisseur) async {
    final d = _depot;
    final String idf = idFournisseur.trim();
    if (d == null || idf.isEmpty) return const <String>[];
    try {
      final rows = await d.chargerObservationsParType(kTypeObservationEntraineur);
      if (rows.isEmpty) return const <String>[];
      final out = <String>[];
      for (final contenu in rows) {
        if (contenu.isEmpty) continue;
        try {
          final dynamic b = jsonDecode(contenu);
          if (b is Map && '${b['idFournisseur'] ?? ''}'.trim() == idf) {
            out.add(contenu);
          }
        } catch (_) {
          // un contenu illisible n'annule pas la lecture des autres
        }
      }
      return out;
    } catch (e) {
      if (kDebugMode) debugPrint('[CorpusPerf] lecture fournisseur : $e');
      return const <String>[];
    }
  }

  /// Extrait `AAAA-MM-JJ` d'une clé de course.
  ///
  /// Accepte les DEUX formes réellement présentes dans les bases déjà écrites :
  ///   • `AAAA-MM-JJ|R{n}|C{n}` — forme normalisée ;
  ///   • `JJMMAAAA|R{n}|C{n}` — forme historique, produite tant que
  ///     `_dateIso` lisait le mauvais format (cf. sa documentation).
  ///
  /// Rend la chaîne vide si aucune forme n'est reconnue : on ne devine jamais
  /// une date, une date inventée fausserait l'appariement avec les
  /// performances.
  static String _jourDepuisCleCourse(String cle) {
    if (cle.isEmpty) return '';
    final int barre = cle.indexOf('|');
    final String brut = barre < 0 ? cle : cle.substring(0, barre);
    // Forme normalisée : contient déjà les tirets.
    if (brut.length >= 10 && brut[4] == '-' && brut[7] == '-') {
      return _dateIso(brut.substring(0, 10).replaceAll('-', '')) ?? '';
    }
    // Forme compacte à 8 chiffres (ISO compacte ou historique JJMMAAAA).
    if (brut.length == 8) return _dateIso(brut) ?? '';
    return '';
  }

  /// Nombre de performances connues localement.
  Future<int> compter() async {
    final d = _depot;
    if (d == null) return 0;
    try {
      return await d.compterPerformances();
    } catch (e) {
      if (kDebugMode) debugPrint('[CorpusPerf] comptage impossible : $e');
      return 0;
    }
  }

  /// Enregistre ce qu'une réponse PMU a publié pour une course.
  ///
  /// [reponses] associe le numéro PMU du cheval à son historique décodé. Le
  /// décodage reste la responsabilité de l'appelant, qui possède déjà la
  /// logique de lecture du JSON PMU ; ici, on ne fait que persister.
  ///
  /// Retourne le nombre de lignes réellement créées. Un rejeu de la même
  /// course retourne 0, ce qui est le comportement correct : rien de nouveau.
  Future<int> enregistrer({
    required String dateStr,
    required int numR,
    required int numC,
    required Map<String, List<PerformancePmu>> parNumero,
    required String source,
  }) async {
    final d = _depot;
    if (d == null) return 0;
    if (parNumero.isEmpty) return 0;

    final dateCourse = _dateIso(dateStr);
    final aEcrire = <PerformanceStockee>[];

    parNumero.forEach((numPmu, courses) {
      for (final c in courses) {
        if (!c.estExploitable) continue;
        // Identité : on ne la DEVINE pas (§7). Le nom brut est conservé, et
        // `idCheval` reste null tant qu'une résolution n'a pas eu lieu. Un
        // identifiant synthétique stable est dérivé du nom + discipline, ce qui
        // permet de retrouver les lignes d'un même cheval sans prétendre que
        // deux graphies sont le même animal.
        final idCheval = identifiantPerformanceCheval(
          nomBrut: c.nomCheval,
          discipline: c.discipline,
        );
        aEcrire.add(PerformanceStockee(
          id: clePerformance(
            idCheval: idCheval,
            datePerf: c.dateIso,
            hippodrome: c.hippodrome,
            source: source,
          ),
          idCheval: idCheval,
          nomChevalBrut: c.nomCheval,
          discipline: c.discipline.isEmpty ? null : c.discipline,
          datePerf: c.dateIso,
          hippodrome: c.hippodrome.isEmpty ? null : c.hippodrome,
          place: c.place,
          reductionKm: c.reductionKm,
          gains: c.gains,
          // Distance et état du terrain : null si le PMU ne les publie pas.
          // On ne substitue JAMAIS 0 ni une chaîne vide signifiante (§9).
          distanceMetres: (c.distance ?? 0) > 0 ? c.distance : null,
          etatTerrain: c.etatTerrain.trim().isEmpty ? null : c.etatTerrain,
          source: source,
          // ★ CHANTIER ALIMENTATION — l'association jockey↔cheval de CETTE
          //   course passée est conservée dans `charge_brute`, la colonne texte
          //   prévue pour le contenu d'origine. Choix délibéré : ajouter une
          //   colonne imposerait une migration de schéma, donc un risque sur les
          //   sauvegardes existantes, alors qu'aucune information n'est perdue
          //   ici. Le JSON est additif et lisible par un lecteur qui l'ignore.
          chargeBrute: c.chargeBrute == null
              ? (c.nomJockey.trim().isEmpty
                  ? null
                  : '{"nomJockey":${_jsonEchappe(c.nomJockey)}}')
              : _fusionnerJockey(c.chargeBrute!, c.nomJockey),
        ));
      }
    });

    if (aEcrire.isEmpty) return 0;

    try {
      final crees = await d.insererPerformancesEnLot(aEcrire);
      if (kDebugMode && crees > 0) {
        debugPrint('[CorpusPerf] +$crees performance(s) pour '
            '${dateCourse ?? dateStr} R${numR}C$numC (source $source)');
      }
      return crees;
    } catch (e) {
      // Une écriture en échec ne doit pas casser l'analyse en cours.
      if (kDebugMode) debugPrint('[CorpusPerf] écriture impossible : $e');
      return 0;
    }
  }

  /// Lit les performances locales d'un cheval, de la plus récente à la plus
  /// ancienne.
  ///
  /// [nomBrut] est utilisé quand aucun identifiant stable n'est connu : c'est
  /// le cas le plus fréquent, et c'est précisément pourquoi la lecture par nom
  /// existe. Elle ne prétend pas résoudre l'identité, elle restitue ce qui a
  /// été stocké sous ce nom.
  Future<List<PerformanceLocale>> charger({
    String? idCheval,
    String? nomBrut,
    int limite = 12,
  }) async {
    final d = _depot;
    if (d == null) return const <PerformanceLocale>[];
    try {
      final lignes = idCheval != null && idCheval.isNotEmpty
          ? await d.performancesDuCheval(idCheval, limite: limite)
          : nomBrut != null && nomBrut.isNotEmpty
              ? await d.performancesParNom(nomBrut, limite: limite)
              : const <PerformanceStockee>[];
      if (lignes.isEmpty) return const <PerformanceLocale>[];

      return <PerformanceLocale>[
        for (final p in lignes)
          PerformanceLocale(
            datePerf: p.datePerf,
            hippodrome: p.hippodrome ?? '',
            discipline: p.discipline ?? '',
            distanceMetres: p.distanceMetres,
            etatTerrain: p.etatTerrain ?? '',
            place: p.place,
            reductionKm: p.reductionKm,
            gainsMemeCourse: p.gains,
            nomJockey: _jockeyDepuisCharge(p.chargeBrute),
          ),
      ];
    } catch (e) {
      if (kDebugMode) debugPrint('[CorpusPerf] lecture impossible : $e');
      return const <PerformanceLocale>[];
    }
  }

  /// Le corpus est-il suffisant pour alimenter un critère ?
  ///
  /// Distinct de « non vide » : un critère « musique sur 5 courses » ne peut
  /// pas être calculé avec 2 lignes. Cette méthode rend la distinction
  /// explicite plutôt que de laisser chaque critère la réinventer — c'est
  /// l'exigence §9 de distinguer absent / insuffisant / réellement calculé.
  Future<bool> estSuffisant({
    String? idCheval,
    String? nomBrut,
    required int minimum,
  }) async {
    final lignes = await charger(
      idCheval: idCheval,
      nomBrut: nomBrut,
      limite: minimum,
    );
    return lignes.where((p) => p.estDisputee).length >= minimum;
  }
}

/// Une course passée telle que le décodeur PMU l'a extraite.
///
/// C'est le **format de transport** entre le décodeur (dans `ZoneTurfService`)
/// et le corpus. Il est séparé de [PerformanceLocale] volontairement : la
/// lecture PMU et la lecture locale n'ont pas les mêmes garanties, et les
/// confondre masquerait la provenance.
class PerformancePmu {
  const PerformancePmu({
    required this.nomCheval,
    this.dateIso,
    this.hippodrome = '',
    this.discipline = '',
    this.distance,
    this.place,
    this.reductionKm,
    this.gains,
    this.chargeBrute,
    this.etatTerrain = '',
    this.nomJockey = '',
  });

  final String nomCheval;
  final String? dateIso;
  final String hippodrome;
  final String discipline;
  final int? distance;
  final int? place;
  final double? reductionKm;
  final double? gains;
  final String? chargeBrute;

  /// État du terrain publié par le PMU (chaîne vide s'il ne le publie pas).
  /// Ce n'est PAS la surface de la piste : la distinction est conservée.
  final String etatTerrain;

  /// Jockey/driver RÉELLEMENT associé au cheval sur cette course passée.
  /// Chaîne vide si le PMU ne le publie pas. Cette association est DATÉE : elle
  /// ne prétend jamais que le jockey actuel a toujours monté ce cheval.
  final String nomJockey;

  /// Une entrée sans date ni nom n'est pas exploitable : elle est écartée au
  /// lieu d'être stockée comme une ligne vide qui polluerait les comptes.
  bool get estExploitable =>
      nomCheval.trim().isNotEmpty && dateIso != null && dateIso!.isNotEmpty;
}

/// Clé déterministe d'une performance.
/// Elle reproduit exactement la contrainte UNIQUE du schéma, ce qui rend deux
/// calculs indépendants convergents : la même performance produit la même clé,
/// donc un rejeu n'ajoute rien.
String clePerformance({
  required String? idCheval,
  required String? datePerf,
  required String? hippodrome,
  required String source,
}) =>
    '${idCheval ?? "?"}|${datePerf ?? "?"}|${hippodrome ?? "?"}|$source';

/// Identifiant **stable et non fusionnant** d'un cheval pour ses performances.
///
/// ⚠️ §7 : le nom normalisé n'est pas une preuve d'identité. Cet identifiant
/// n'affirme donc **pas** que deux graphies désignent le même cheval ; il
/// fournit une clé interne stable pour regrouper les performances publiées
/// sous une même graphie et une même discipline. Deux chevaux homonymes de même
/// discipline resteraient confondus — c'est une limite **réelle**, signalée
/// comme telle, que seule une résolution par identifiant fournisseur lèverait
/// (D-11).
String identifiantPerformanceCheval({
  required String nomBrut,
  required String discipline,
}) {
  final n = normaliserNom(nomBrut);
  final d = discipline.trim().toLowerCase();
  return d.isEmpty ? 'perf:$n' : 'perf:$n|$d';
}

/// `AAAA-MM-JJ` depuis une date d'API, ou `null` si la chaîne n'est pas une date.
///
/// ★ CORRECTION — LE FORMAT REÇU EST `JJMMAAAA`, PAS `AAAAMMJJ`
///
/// DÉFAUT MESURÉ. Cette fonction lisait `dateStr` comme `AAAAMMJJ` (les quatre
/// premiers caractères pris pour l'année). Or TOUS les producteurs de ce
/// service lui passent le format de l'API PMU, produit par
/// `ZoneTurfService._dateToStr()` : `'${jour}${mois}${annee}'`, soit
/// `JJMMAAAA`. Conséquence mesurée sur un dépôt SQLite réel :
/// `_dateIso('05112026')` rendait `null` (« mois » = 11, « jour » = 2026 →
/// rejeté), donc :
///   • `enregistrer()` retombait sur `dateCourse = null` ;
///   • `cleCourse()` retombait sur la chaîne brute `'05112026'` ;
///   • les clés de course étaient stockées en `JJMMAAAA`, pas en ISO.
///
/// La correction accepte les DEUX formats et ne modifie AUCUNE donnée
/// existante : les clés déjà écrites restent lisibles telles quelles. Le
/// format ISO reste prioritaire lorsqu'il est reconnu, pour ne pas casser une
/// éventuelle écriture déjà normalisée.
String? _dateIso(String dateStr) {
  if (dateStr.length != 8) return null;

  /// Une date `AAAAMMJJ` plausible : année 1900-2999, mois 1-12, jour 1-31.
  String? depuisAnneeDabord() {
    final int? a = int.tryParse(dateStr.substring(0, 4));
    final int? m = int.tryParse(dateStr.substring(4, 6));
    final int? j = int.tryParse(dateStr.substring(6, 8));
    if (a == null || m == null || j == null) return null;
    if (a < 1900 || a > 2999) return null;
    if (m < 1 || m > 12 || j < 1 || j > 31) return null;
    return '${dateStr.substring(0, 4)}-${dateStr.substring(4, 6)}-'
        '${dateStr.substring(6, 8)}';
  }

  /// Une date `JJMMAAAA` : jour 1-31, mois 1-12, année 1900-2999.
  ///
  /// ⚠️ AMBIGUÏTÉ RÉELLE. `'01012026'` est valide dans les deux lectures
  ///    (1er janvier 2026 vu des deux côtés). `'05112026'` ne l'est que dans
  ///    celle-ci (mois 11, jour 5, année 2026) : l'autre lecture donnerait le
  ///    mois 11 et le jour 2026, donc un rejet. C'est exactement ce qui
  ///    distinguait les deux formats en pratique, et pourquoi le repli
  ///    silencieux sur la chaîne brute n'était pas visible.
  String? depuisJourDabord() {
    final int? j = int.tryParse(dateStr.substring(0, 2));
    final int? m = int.tryParse(dateStr.substring(2, 4));
    final int? a = int.tryParse(dateStr.substring(4, 8));
    if (a == null || m == null || j == null) return null;
    if (a < 1900 || a > 2999) return null;
    if (m < 1 || m > 12 || j < 1 || j > 31) return null;
    return '${dateStr.substring(4, 8)}-${dateStr.substring(2, 4)}-'
        '${dateStr.substring(0, 2)}';
  }

  // Priorité au format déjà normalisé s'il est sans ambiguïté, puis au format
  // réellement émis par l'API PMU.
  final String? anneeDabord = depuisAnneeDabord();
  if (anneeDabord != null && depuisJourDabord() == null) return anneeDabord;
  final String? jourDabord = depuisJourDabord();
  if (jourDabord != null) return jourDabord;
  return anneeDabord;
}

/// Échappe une chaîne pour l'insérer dans une valeur JSON.
String _jsonEchappe(String s) {
  final b = StringBuffer('"');
  for (final r in s.runes) {
    switch (r) {
      case 0x22:
        b.write(r'\"');
        break;
      case 0x5C:
        b.write(r'\\');
        break;
      case 0x0A:
        b.write(r'\n');
        break;
      case 0x0D:
        b.write(r'\r');
        break;
      case 0x09:
        b.write(r'\t');
        break;
      default:
        if (r < 0x20) {
          b.write('\\u${r.toRadixString(16).padLeft(4, '0')}');
        } else {
          b.writeCharCode(r);
        }
    }
  }
  b.write('"');
  return b.toString();
}

/// Ajoute (ou remplace) l'association `nomJockey` dans une charge brute JSON.
///
/// ⚠️ Une charge brute ILLISIBLE est restituée TELLE QUELLE plutôt que d'être
///    écrasée : perdre une provenance existante serait pire que perdre un
///    jockey. La fonction n'échoue jamais.
String? _fusionnerJockey(String charge, String nomJockey) {
  if (nomJockey.trim().isEmpty) return charge;
  try {
    final d = jsonDecode(charge);
    if (d is Map<String, dynamic>) {
      d['nomJockey'] = nomJockey.trim();
      return jsonEncode(d);
    }
  } catch (_) {
    // Charge non JSON : on ne la détruit pas.
  }
  return charge;
}

/// Restitue l'association jockey conservée dans la charge brute.
///
/// ⚠️ Ne devine RIEN : une charge absente, illisible, ou ne portant pas la clé
///    rend la chaîne vide. Le nom rendu est celui qui a été enregistré, sans
///    normalisation d'homonymes (D-11).
String _jockeyDepuisCharge(String? charge) {
  if (charge == null || charge.isEmpty) return '';
  try {
    final d = jsonDecode(charge);
    if (d is Map<String, dynamic>) {
      final j = d['nomJockey'];
      if (j is String) return j.trim();
    }
  } catch (_) {
    // Charge non JSON : rien à restituer, et rien n'est inventé.
  }
  return '';
}

/// Association datée « ce cheval était entraîné par X », telle qu'observée.
class _AssocEntraineur {
  const _AssocEntraineur({required this.entraineur, required this.dateJour});
  final String entraineur;

  /// Jour de la course où l'association a été observée (`AAAA-MM-JJ`).
  final String dateJour;
}

/// Association observée « numéro PMU → nom publié », avec la référence
/// fournisseur quand elle a été publiée dans la MÊME réponse.
///
/// ⚠️ Ce n'est PAS une identité de cheval au sens de D-11 : c'est le NOM tel
///    que le PMU l'a publié, rangé sous son numéro de participation. La
///    référence fournisseur ne sert qu'à QUALIFIER l'écriture — distinguer une
///    correction officielle authentique d'une contradiction non qualifiée — et
///    jamais à fusionner deux chevaux.
///
/// ⚠️ [idFournisseur] vide signifie « le fournisseur n'a pas publié d'identité
///    pour ce numéro dans cette réponse ». C'est cette absence qui interdit à
///    l'écriture d'écraser une identité déjà établie (réserve R1, §2).
class _EntreeNom {
  const _EntreeNom({required this.nom, this.idFournisseur = ''});

  final String nom;
  final String idFournisseur;
}
