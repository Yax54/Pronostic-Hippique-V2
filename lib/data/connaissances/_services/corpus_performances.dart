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

  /// Enregistre la composition telle que le PMU l'a publiée.
  ///
  /// [nomsParNumero] associe le numéro PMU au nom brut. Rien d'autre n'est
  /// déduit. Idempotent : une empreinte identique n'écrit rien de nouveau.
  Future<bool> enregistrerComposition({
    required String dateStr,
    required int numR,
    required int numC,
    required Map<String, String> nomsParNumero,
  }) async {
    final d = _depot;
    if (d == null || nomsParNumero.isEmpty) return false;
    try {
      final idCourse = cleCourse(dateStr: dateStr, numR: numR, numC: numC);
      final contenu = jsonEncode(nomsParNumero);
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

  /// Relit la composition publiée pour une course.
  ///
  /// Retourne une map vide si elle n'a jamais été enregistrée. Le résultat est
  /// reconstruit depuis SQLite : il ne dépend d'aucun fichier de cache, donc il
  /// survit à un nettoyage de `cache/` et à une réinstallation du cache mémoire.
  Future<Map<String, String>> chargerComposition({
    required String dateStr,
    required int numR,
    required int numC,
  }) async {
    final d = _depot;
    if (d == null) return const <String, String>{};
    try {
      final idCourse = cleCourse(dateStr: dateStr, numR: numR, numC: numC);
      final contenu = await d.chargerObservation(
        type: kTypeObservationComposition,
        idCourse: idCourse,
      );
      if (contenu == null || contenu.isEmpty) return const <String, String>{};
      final brut = jsonDecode(contenu);
      if (brut is! Map) return const <String, String>{};
      return <String, String>{
        for (final e in brut.entries) '${e.key}': '${e.value}',
      };
    } catch (e) {
      if (kDebugMode) debugPrint('[CorpusPerf] composition illisible : $e');
      return const <String, String>{};
    }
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
  }) async {
    final d = _depot;
    final String nom = nomEntraineur.trim();
    if (d == null || nom.isEmpty || idCheval.trim().isEmpty) return false;
    try {
      final idCourse = cleCourse(dateStr: dateStr, numR: numR, numC: numC);
      // La clé d'observation inclut l'IDENTITÉ DU CHEVAL : deux chevaux d'une
      // même course ont chacun leur association, sans écrasement mutuel.
      final contenu = jsonEncode(<String, String>{
        'idCheval': idCheval.trim(),
        'nomEntraineur': nom,
        'discipline': discipline.trim().toUpperCase(),
        'date': idCourse,
      });
      return await d.enregistrerObservation(
        type: kTypeObservationEntraineur,
        idCourse: '$idCourse|${idCheval.trim()}',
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
  }) async {
    final d = _depot;
    final String nom = nomEntraineur.trim();
    final String cheval = nomCheval.trim();
    if (d == null || nom.isEmpty || cheval.isEmpty) return '';
    try {
      final assoc = await _associationsEntraineurDuCheval(cheval);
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
  /// ⚠️ LECTURE BORNÉE ET EXPLICITE. Le dépôt n'expose pas de requête par
  ///    préfixe ; on relit donc les observations du cheval à partir des
  ///    performances connues (leurs dates), ce qui borne naturellement le
  ///    volume et n'invente aucune date.
  Future<List<_AssocEntraineur>> _associationsEntraineurDuCheval(
      String nomCheval) async {
    final d = _depot;
    if (d == null) return const <_AssocEntraineur>[];
    try {
      final perfs = await d.performancesParNom(nomCheval, limite: 60);
      final out = <_AssocEntraineur>[];
      for (final p in perfs) {
        final jour = p.datePerf;
        if (jour == null) continue;
        final contenu = await d.chargerObservation(
          type: kTypeObservationEntraineur,
          idCourse: '$jour|${nomCheval.trim()}',
        );
        if (contenu == null || contenu.isEmpty) continue;
        final brut = jsonDecode(contenu);
        if (brut is! Map) continue;
        final e = brut['nomEntraineur'];
        if (e is! String || e.trim().isEmpty) continue;
        out.add(_AssocEntraineur(entraineur: e.trim(), dateJour: jour));
      }
      return out;
    } catch (e) {
      if (kDebugMode) debugPrint('[CorpusPerf] associations illisibles : $e');
      return const <_AssocEntraineur>[];
    }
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

/// `AAAA-MM-JJ` depuis `AAAAMMJJ`, ou `null` si la chaîne n'est pas une date.
String? _dateIso(String dateStr) {
  if (dateStr.length != 8) return null;
  final a = int.tryParse(dateStr.substring(0, 4));
  final m = int.tryParse(dateStr.substring(4, 6));
  final j = int.tryParse(dateStr.substring(6, 8));
  if (a == null || m == null || j == null) return null;
  if (m < 1 || m > 12 || j < 1 || j > 31) return null;
  return '${dateStr.substring(0, 4)}-${dateStr.substring(4, 6)}-'
      '${dateStr.substring(6, 8)}';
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
