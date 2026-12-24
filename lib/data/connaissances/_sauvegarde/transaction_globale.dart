/// Transaction couvrant **tous** les supports de stockage de l'application.
///
/// Consigne §16 / §23 / §4 du présent tour. Le point de départ est une
/// constatation mesurable, pas une opinion :
///
/// > **Une transaction SQLite ne protège que SQLite.**
///
/// L'application persiste dans quatre supports distincts :
///
/// | Support | Transaction native | Ce que cela implique |
/// |---|---|---|
/// | SQLite (`pronostic.db`) | oui | peut être annulé par le moteur |
/// | SharedPreferences | **non** | un `setString` est définitif une fois écrit |
/// | Fichiers permanents (`archives/`, `config/`) | **non** | un `writeAsString` est définitif |
/// | Sauvegardes exportées (`sauvegardes/`) | non (mais atomique par `.tmp`+rename) | déjà protégé par `FormatSauvegarde` |
///
/// Il est donc impossible de rendre une restauration atomique au sens d'un
/// `ROLLBACK` unique. La seule garantie atteignable, et celle implémentée ici,
/// est :
///
/// 1. **Instantané complet et vérifié AVANT la première écriture.** Les quatre
///    supports sont capturés dans un même fichier `.ptg`. Aucune donnée n'est
///    touchée avant que cet instantané soit écrit **et relu et vérifié**.
/// 2. **Journal d'intention.** Avant d'écrire, la liste exacte des clés
///    SharedPreferences qui vont être modifiées est consignée dans le journal
///    du dépôt. Après une interruption, ce journal permet de savoir ce qui a pu
///    être appliqué, au lieu de le supposer.
/// 3. **Retour arrière complet.** `annuler()` restaure les quatre supports
///    depuis l'instantané : SQLite par recopie transactionnelle, puis
///    SharedPreferences clé par clé (valeurs d'origine **et suppressions**),
///    puis les fichiers permanents.
/// 4. **Aucune suppression de donnée locale.** La restauration ajoute et
///    remplace ; elle ne supprime rien. Un retour arrière, lui, doit pouvoir
///    supprimer une clé qui n'existait pas avant : c'est le seul cas où une
///    suppression est légitime, et elle est alors *restauratrice*.
///
/// Ce que cette classe ne peut pas garantir, et qui est dit explicitement :
/// si le processus est tué pendant `annuler()`, l'état peut rester mixte. La
/// seule protection possible dans ce cas est de rejouer `annuler()` depuis le
/// même instantané, qui est idempotent par construction (il réécrit l'état
/// complet, il ne le modifie pas de façon incrémentale).
library;

import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../_adapters/depot_sqlite.dart';
import 'format_sauvegarde.dart';
import '../../../services/prefs_coherence.dart';

/// Une valeur SharedPreferences avec son type d'origine.
///
/// Le type est conservé parce qu'il porte une information : une chaîne `"3"`
/// et un entier `3` ne sont pas la même donnée, et `SharedPreferences` les
/// stocke différemment. Restaurer l'un pour l'autre changerait le comportement
/// de l'application sans qu'aucune erreur ne soit levée.
class ValeurPref {
  const ValeurPref(this.type, this.valeur);

  /// `StringList`, `String`, `int`, `double` ou `bool`.
  final String type;
  final Object? valeur;

  Map<String, Object?> toJson() => <String, Object?>{
        'type': type,
        'value': valeur,
      };

  static ValeurPref? fromJson(Object? brut) {
    if (brut is! Map) return null;
    final type = '${brut['type']}';
    final v = brut['value'];
    switch (type) {
      case 'StringList':
        if (v is! List) return null;
        return ValeurPref(
          type,
          <String>[for (final e in v) '$e'],
        );
      case 'String':
      case 'int':
      case 'double':
      case 'bool':
        if (v == null) return null;
        return ValeurPref(type, v);
      default:
        return null;
    }
  }

  @override
  String toString() => 'ValeurPref($type)';
}

/// Lecture et écriture typées de SharedPreferences.
///
/// Volontairement séparé du coordinateur : la logique de transaction ne doit pas
/// dépendre des subtilités de `SharedPreferences` (notamment le fait qu'une clé
/// absente et une clé nulle sont indiscernables de l'extérieur).
class MagasinPrefs {
  const MagasinPrefs();

  /// Lit une clé en conservant son type réel, ou `null` si elle n'existe pas.
  ValeurPref? lire(SharedPreferences prefs, String cle) {
    if (!prefs.containsKey(cle)) return null;
    final v = prefs.get(cle);
    if (v == null) return null;
    if (v is String) return ValeurPref('String', v);
    if (v is bool) return ValeurPref('bool', v);
    if (v is int) return ValeurPref('int', v);
    if (v is double) return ValeurPref('double', v);
    if (v is List) return ValeurPref('StringList', <String>[for (final e in v) '$e']);
    // Un type inconnu n'est pas deviné : il est ignoré et donc signalé par son
    // absence, jamais converti au hasard.
    return null;
  }

  /// Écrit une valeur en respectant son type d'origine.
  ///
  /// Lève si le type est inconnu : mieux vaut un échec visible qu'une écriture
  /// dans le mauvais type, qui ne se manifesterait que bien plus tard.
  ///
  /// ★★ RENDU `bool` — DÉFAUT MESURÉ (témoin TG67) :
  ///    `SharedPreferences.setString` et consorts RETOURNENT un booléen
  ///    (`false` = le magasin a REFUSÉ, sans lever). Cette méthode ne rendait
  ///    rien (`Future<void>`) : le booléen était donc JETÉ. Un retour arrière
  ///    dont une écriture était refusée laissait la clé à sa valeur modifiée
  ///    tout en annonçant `reussie: true` — un FAUX SUCCÈS, exactement ce que
  ///    ARB-39 et ARB-43 interdisent.
  ///    Le booléen est désormais PROPAGÉ ; l'appelant décide (ici : échec).
  Future<bool> ecrire(
    SharedPreferences prefs,
    String cle,
    ValeurPref valeur,
  ) async {
    switch (valeur.type) {
      case 'StringList':
        return PrefsCoherence.instance.ecrire(() => prefs.setStringList(
          cle,
          <String>[for (final e in (valeur.valeur as List)) '$e'],
        ));
      case 'String':
        return PrefsCoherence.instance.ecrire(() => prefs.setString(cle, valeur.valeur as String));
      case 'int':
        return PrefsCoherence.instance.ecrire(() => prefs.setInt(cle, (valeur.valeur as num).toInt()));
      case 'double':
        return PrefsCoherence.instance.ecrire(() => prefs.setDouble(cle, (valeur.valeur as num).toDouble()));
      case 'bool':
        return PrefsCoherence.instance.ecrire(() => prefs.setBool(cle, valeur.valeur as bool));
      default:
        throw ArgumentError('type SharedPreferences inconnu : ${valeur.type}');
    }
  }

  /// Capture toutes les clés, ou seulement celles demandées.
  ///
  /// [filtre] permet de ne pas copier des caches volumineux et reconstructibles.
  /// Toute exclusion doit être justifiée par l'appelant : ce magasin ne décide
  /// pas seul de ce qui est jetable.
  Map<String, Object?> capturer(
    SharedPreferences prefs, {
    bool Function(String cle)? filtre,
  }) {
    final out = <String, Object?>{};
    for (final cle in prefs.getKeys()) {
      if (filtre != null && !filtre(cle)) continue;
      final v = lire(prefs, cle);
      if (v == null) continue;
      out[cle] = v.toJson();
    }
    return out;
  }
}

/// Résultat d'un retour arrière.
class ResultatAnnulation {
  const ResultatAnnulation({
    required this.reussie,
    required this.eloRestaures,
    required this.prefsEcrites,
    required this.prefsSupprimees,
    required this.fichiersRestaures,
    this.fichiersSupprimes = 0,
    this.erreur,
  });

  final bool reussie;
  final int eloRestaures;
  final int prefsEcrites;
  final int prefsSupprimees;
  final int fichiersRestaures;

  /// ★ ARB-43 — fichiers APPARUS pendant la transaction, retirés parce qu'ils
  /// relevaient du périmètre capturé. Distinct de [fichiersRestaures] : l'un
  /// compte des restitutions, l'autre des retraits.
  final int fichiersSupprimes;

  final String? erreur;

  Map<String, Object?> toJson() => <String, Object?>{
        'reussie': reussie,
        'elo_restaures': eloRestaures,
        'prefs_ecrites': prefsEcrites,
        'prefs_supprimees': prefsSupprimees,
        'fichiers_restaures': fichiersRestaures,
        'fichiers_supprimes': fichiersSupprimes,
        'erreur': erreur,
      };
}

/// Transaction couvrant SharedPreferences, SQLite et les fichiers permanents.
class TransactionGlobale {
  TransactionGlobale({
    required this.depot,
    required this.dossierTemp,
    required this.dossierBase,
    this.versionLocale = 'inconnue',
  });

  final DepotSqlite depot;
  final String dossierTemp;

  /// Racine contenant `base/`, `archives/`, `config/`, `sauvegardes/`, `temp/`.
  final String dossierBase;

  final String versionLocale;

  static const FormatSauvegarde _format = FormatSauvegarde();
  static const MagasinPrefs _magasin = MagasinPrefs();

  /// Clés SharedPreferences dont la présence est indispensable à l'application.
  ///
  /// Cette liste sert au contrôle de cohérence APRÈS restauration : si une de
  /// ces clés disparaît alors qu'elle existait avant, la restauration est
  /// signalée comme destructive. Elle n'en supprime aucune et n'en exige aucune.
  static const List<String> clesCritiques = <String>[
    'ia_poids_v3',
    'ia_pronostics_v2_gz',
    'ia_rapports_v1',
    'ia_bilans_semaine_v1',
    'ia_bilans_mois_v1',
    'ia_journal_v2',
    'elo_service',
    'user_predictions_v2',
  ];

  // ─────────────────────────────────────────────────────────────────────────
  //  INSTANTANÉ
  // ─────────────────────────────────────────────────────────────────────────

  /// Capture les supports demandés et écrit un instantané vérifié.
  ///
  /// [supports] restreint la capture aux seuls supports EFFECTIVEMENT modifiés
  /// par l'opération qui la demande.
  ///
  /// ⚠️ POURQUOI CE PARAMÈTRE EXISTE (ARB-39). Un instantané qui contient un
  ///    bloc `prefs_complet` autorise `annuler()` à RÉÉCRIRE les préférences.
  ///    Capturer les préférences pour une opération qui n'y touche pas, c'est
  ///    donner au retour arrière le pouvoir de modifier un support qui n'a pas
  ///    bougé — et, si les préférences ont légitimement changé entre-temps,
  ///    d'écraser un état plus récent.
  ///
  ///    Un support absent de l'instantané est un support que `annuler()` ne
  ///    touchera PAS : son bloc est absent, donc la branche correspondante est
  ///    sautée. Le périmètre de la protection et celui de la modification
  ///    doivent coïncider, pas se déborder.
  ///
  ///    ⚠️ COROLLAIRE, ET C'EST LE POINT DE SÛRETÉ : un support MODIFIÉ mais
  ///       NON capturé serait une perte définitive, puisque `annuler()` ne
  ///       pourrait pas le rétablir. L'appelant doit donc inclure TOUT ce qu'il
  ///       modifie. Le défaut est la capture intégrale (les trois supports).
  ///
  /// Lève si l'instantané ne peut pas être écrit **ou relu** : l'appelant ne
  /// doit alors rien modifier. C'est ce qui rend l'espace insuffisant
  /// inoffensif — l'échec survient avant toute écriture de données.
  Future<InstantaneGlobal> capturer({
    required String nom,
    List<String> exclusionsJustifiees = const <String>[],
    Set<String> supports = const <String>{
      'sqlite_complet',
      'prefs_complet',
      'fichiers_permanents',
    },
  }) async {
    final horodatage = DateTime.now().toUtc();
    final chemin = '$dossierTemp/${nom}_'
        '${horodatage.millisecondsSinceEpoch}.ptg';

    final blocs = <Map<String, Object?>>[];
    var inventaireSqlite = <String, int>{};
    var clesPrefs = <String, Object?>{};
    var fichiers = <String, Object?>{};
    // ★ ARB-43 — `null` tant qu'aucun périmètre n'a été mesuré. Ce n'est qu'en
    //   présence du support `fichiers_permanents` qu'un périmètre existe : une
    //   capture limitée à SQLite ne doit surtout pas déclarer « aucun fichier
    //   n'existait », ce qui autoriserait une suppression généralisée.
    Map<String, List<String>>? perimetreFichiers;

    if (supports.contains('sqlite_complet')) {
      // 1. SQLite : copie cohérente produite par le moteur, sans passage en RAM.
      final cheminSqlite = '$dossierTemp/${nom}_sqlite_'
          '${horodatage.millisecondsSinceEpoch}.db';
      inventaireSqlite = await depot.instantaneVers(cheminSqlite);
      final octetsSqlite = await File(cheminSqlite).readAsBytes();
      blocs.add(FormatSauvegarde.bloc(
        nom: 'sqlite_complet',
        categorie: 'base_structuree',
        nature: NatureBloc.permanente,
        contenu: <String, Object?>{
          'base64': base64Encode(octetsSqlite),
          'inventaire': inventaireSqlite,
          'octets': octetsSqlite.length,
        },
        provenance: 'VACUUM INTO avant écriture',
        nbEnregistrements:
            inventaireSqlite.values.fold<int>(0, (s, n) => s + n),
      ));
      if (await File(cheminSqlite).exists()) await File(cheminSqlite).delete();
    }

    if (supports.contains('prefs_complet')) {
      // 2. SharedPreferences : toutes les clés, avec leur type. Les caches
      //    explicitement volatils sont exclus par [exclusionsJustifiees], et
      //    par la politique d'exclusion du service : les deux se composent.
      //
      //    ★ ARB-43 — L'EXCLUSION EST APPLIQUÉE ICI, PAS SEULEMENT OFFERTE.
      //
      //    `[MESURÉ]` Avant cette correction, le filtre ne dépendait QUE de
      //    [exclusionsJustifiees], et AUCUN appelant de production ne passait
      //    cet argument (`grep -rn ".capturer(" lib/` : les deux appelants de
      //    `Restaurateur` l'omettaient). Les caches étaient donc réellement
      //    capturés dans l'instantané de retour arrière. Une capacité jamais
      //    exercée n'est pas une protection.
      //
      //    ⚠️ AUCUNE SECONDE POLITIQUE N'EST INVENTÉE : c'est la liste de
      //    préfixes déjà présente dans cette classe (`_estCleVolatile`) qui est
      //    réutilisée, et l'appelant peut toujours l'ÉTENDRE nommément.
      final prefs = await SharedPreferences.getInstance();
      // ★ COHÉRENCE PREFS : capture prise APRÈS relecture du stockage, car
      //   `capturer()` énumère `getKeys()` (cache du greffon) — un cache
      //   amputé produirait un instantané incomplet, donc un retour arrière
      //   qui ne restaure pas tout.
      await PrefsCoherence.instance.reload();
      final capture = _magasin.capturer(
        prefs,
        filtre: (cle) =>
            !_estCleVolatile(cle) &&
            !exclusionsJustifiees.any(cle.startsWith),
      );
      clesPrefs = capture;
      blocs.add(FormatSauvegarde.bloc(
        nom: 'prefs_complet',
        categorie: 'parametres_et_memoire',
        nature: NatureBloc.permanente,
        contenu: capture,
        provenance: 'SharedPreferences intégral',
        nbEnregistrements: capture.length,
      ));
    }

    if (supports.contains('fichiers_permanents')) {
      // 3. Fichiers permanents : inventaire des chemins et de leur empreinte.
      //    Le contenu lui-même est inclus pour les fichiers de configuration,
      //    qui sont petits et irremplaçables.
      final capture = await _capturerFichiersPermanents();
      fichiers = capture.contenu;
      perimetreFichiers = capture.perimetre;
      blocs.add(FormatSauvegarde.bloc(
        nom: 'fichiers_permanents',
        categorie: 'fichiers',
        nature: NatureBloc.permanente,
        contenu: capture.contenu,
        provenance: 'archives/ et config/',
        nbEnregistrements: capture.contenu.length,
      ));
    }

    final conteneur = _format.construire(
      blocs: blocs,
      appVersion: versionLocale,
      exclusions: <Map<String, String>>[
        for (final e in exclusionsJustifiees)
          <String, String>{
            'bloc': e,
            'justification': 'cache reconstructible : sa perte ne fait perdre '
                'aucune connaissance (§15)',
          },
      ],
      dependances: <List<String>>[
        if (supports.contains('sqlite_complet') &&
            supports.contains('prefs_complet'))
          const <String>['prefs_complet', 'sqlite_complet'],
      ],
      // ★ ARB-43 — le périmètre voyage AVEC l'instantané, dans son manifeste
      //   (donc couvert par l'empreinte globale).
      perimetreFichiers: perimetreFichiers,
    );
    await _format.ecrireAtomiquement(conteneur, chemin);

    // Relecture obligatoire : un instantané non vérifiable ne protège de rien.
    final verif = _format.verifier(await File(chemin).readAsString());
    if (!verif.utilisable) {
      throw StateError(
        'instantané non vérifiable (${verif.messages.join(" ; ")}) : '
        'aucune écriture ne doit avoir lieu',
      );
    }

    final instantane = InstantaneGlobal(
      chemin: chemin,
      dateCreation: horodatage,
      nbClefsPrefs: clesPrefs.length,
      nbLignesSqlite: inventaireSqlite.values.fold<int>(0, (s, n) => s + n),
      nbFichiers: fichiers.length,
      empreinte: verif.manifeste!.empreinteGlobale,
      clesPrefs: <String>[for (final k in clesPrefs.keys) k],
      inventaireAvant: inventaireSqlite,
    );
    if (kDebugMode) {
      debugPrint('[TransactionGlobale] instantané ${instantane.empreinte} '
          '(${instantane.nbLignesSqlite} lignes SQLite, '
          '${instantane.nbClefsPrefs} clés prefs, '
          '${instantane.nbFichiers} fichiers)');
    }
    return instantane;
  }

  /// Lit les fichiers permanents à conserver, avec leur contenu.
  ///
  /// Seuls les fichiers de `archives/` et `config/` sont lus : `base/` est
  /// couvert par l'instantané SQLite (le lire deux fois gaspillerait de la
  /// mémoire), `cache/` et `temp/` sont reconstructibles et exclus par
  /// construction, `sauvegardes/` contient les sauvegardes déjà exportées par
  /// l'utilisateur — les recopier dans chaque sauvegarde les dupliquerait
  /// indéfiniment, ce qui est exactement ce que §15 interdit.
  ///
  /// ★ ARB-43 — REND AUSSI LE PÉRIMÈTRE PARCOURU.
  ///
  /// `[MESURÉ]` Le contenu seul ne suffit pas à un retour arrière : savoir
  /// quels fichiers ont été CAPTURÉS ne dit pas dans QUELLES RACINES regarder
  /// pour trouver un fichier APPARU pendant la transaction. Sans cette
  /// frontière, une suppression serait soit impossible (faux succès sur un état
  /// mixte), soit spéculative (destruction de données hors périmètre).
  ///
  /// Le périmètre est donc rendu séparément, **et il nomme les racines
  /// effectivement parcourues**, y compris celles qui n'existaient pas au
  /// moment de la capture : un répertoire créé pendant la transaction relève
  /// bien du périmètre, il doit donc figurer ici avec une liste vide.
  Future<({Map<String, Object?> contenu, Map<String, List<String>> perimetre})>
      _capturerFichiersPermanents() async {
    final out = <String, Object?>{};
    final perimetre = <String, List<String>>{};
    for (final sousDossier in <String>['archives', 'config']) {
      // Le périmètre est déclaré AVANT le test d'existence : c'est la seule
      // façon de distinguer « racine parcourue et vide » de « racine jamais
      // regardée ».
      final presents = <String>[];
      perimetre[sousDossier] = presents;
      final racine = Directory('$dossierBase/$sousDossier');
      if (!await racine.exists()) continue;
      await for (final entite in racine.list(recursive: true)) {
        if (entite is! File) continue;
        final relatif =
            entite.path.substring(dossierBase.length + 1).replaceAll('\\', '/');
        presents.add(relatif);
        try {
          final octets = await entite.readAsBytes();
          out[relatif] = <String, Object?>{
            'base64': base64Encode(octets),
            'octets': octets.length,
            'modifie_le': (await entite.stat()).modified.toUtc().toIso8601String(),
          };
        } on FileSystemException {
          // Un fichier illisible est signalé par son absence de la capture,
          // jamais remplacé par un contenu vide qui laisserait croire à un
          // fichier légitimement vide.
          out[relatif] = <String, Object?>{'illisible': true};
        }
      }
    }
    return (contenu: out, perimetre: perimetre);
  }

  // ─────────────────────────────────────────────────────────────────────────
  //  JOURNAL D'INTENTION
  // ─────────────────────────────────────────────────────────────────────────

  /// Consigne l'intention d'écriture avant de commencer.
  ///
  /// [cheminInstantane] n'est pas décoratif : sans lui, une reprise après
  /// interruption ne saurait pas **quel** instantané rejouer, et la protection
  /// deviendrait inutilisable au moment précis où elle sert. Il est donc
  /// obligatoire.
  Future<void> declarerIntention({
    required String operation,
    required List<String> clesPrefsTouchees,
    required String cheminInstantane,
  }) async {
    await depot.journaliser(
      operation: operation,
      etape: 'intention',
      statut: 'declaree',
      detail: jsonEncode(<String, Object?>{
        'instantane': cheminInstantane,
        'cles_prefs': clesPrefsTouchees,
        'nb_cles': clesPrefsTouchees.length,
        'supports': const <String>['sqlite', 'shared_preferences', 'fichiers'],
      }),
    );
  }

  // ─────────────────────────────────────────────────────────────────────────
  //  RETOUR ARRIÈRE
  // ─────────────────────────────────────────────────────────────────────────

  /// Rétablit les quatre supports depuis un instantané.
  ///
  /// Idempotent : rejouer `annuler()` avec le même instantané réécrit l'état
  /// complet, il ne l'altère pas de façon cumulative. C'est ce qui rend une
  /// interruption pendant le retour arrière réparable par un nouveau rejeu.
  Future<ResultatAnnulation> annuler(InstantaneGlobal instantane) async {
    final fichier = File(instantane.chemin);
    if (!await fichier.exists()) {
      return const ResultatAnnulation(
        reussie: false,
        eloRestaures: 0,
        prefsEcrites: 0,
        prefsSupprimees: 0,
        fichiersRestaures: 0,
        erreur: 'instantané introuvable : retour arrière impossible',
      );
    }
    final contenu = await fichier.readAsString();
    final verif = _format.verifier(contenu);
    if (!verif.utilisable) {
      return ResultatAnnulation(
        reussie: false,
        eloRestaures: 0,
        prefsEcrites: 0,
        prefsSupprimees: 0,
        fichiersRestaures: 0,
        erreur: 'instantané altéré (${verif.blocsAlteres.join(", ")}) : '
            'retour arrière refusé',
      );
    }

    // ★ ARB-39 — UN INSTANTANÉ DOIT PORTER UN MANIFESTE, ET AU MOINS UN SUPPORT.
    //
    //   DÉFAUT QUE J'AI INTRODUIT, MESURÉ PAR `raccordement_backup_test` : en
    //   rendant la lecture des blocs conditionnée à leur présence au manifeste,
    //   un fichier CORROMPU (`{"corrompu":true}`) n'a plus de manifeste, donc
    //   plus aucun bloc n'était lu — et `annuler` rendait `reussie: true` en
    //   n'ayant RIEN rétabli. C'est exactement le faux succès qu'ARB-39
    //   interdit : une opération qui ne fait rien ne doit jamais s'annoncer
    //   réussie.
    //
    //   Un instantané est TOUJOURS produit par `capturer()` : il porte donc
    //   toujours un manifeste et au moins un des trois supports connus. Son
    //   absence signifie que le fichier n'est pas un instantané exploitable.
    final blocsCaptures = <String>{
      for (final b in verif.manifeste?.blocs ?? const <DescriptionBloc>[]) b.nom,
    };
    const supportsConnus = <String>{
      'sqlite_complet',
      'prefs_complet',
      'fichiers_permanents',
    };
    if (verif.manifeste == null) {
      return ResultatAnnulation(
        reussie: false,
        eloRestaures: 0,
        prefsEcrites: 0,
        prefsSupprimees: 0,
        fichiersRestaures: 0,
        erreur: 'instantané sans manifeste : ce n\'est pas un instantané de '
            'retour arrière exploitable. Aucun support n\'a été rétabli, et '
            'rien ne prétend le contraire.',
      );
    }
    if (blocsCaptures.intersection(supportsConnus).isEmpty) {
      return ResultatAnnulation(
        reussie: false,
        eloRestaures: 0,
        prefsEcrites: 0,
        prefsSupprimees: 0,
        fichiersRestaures: 0,
        erreur: 'instantané sans aucun support connu '
            '(${blocsCaptures.join(", ")}) : aucun rétablissement possible',
      );
    }

    var eloRestaures = 0;
    var prefsEcrites = 0;
    var prefsSupprimees = 0;
    var fichiersRestaures = 0;
    // ★ ARB-43 — les fichiers apparus pendant la transaction sont comptés :
    //   un « 0 » doit rester distinguable d'un « périmètre inconnu ».
    var fichiersSupprimes = 0;

    try {
      // ★ ARB-39 — PÉRIMÈTRE : ON NE RÉTABLIT QUE LES SUPPORTS CAPTURÉS.
      //
      //   Or un instantané ARB-39 peut être DÉLIBÉRÉMENT limité à SQLite,
      //   parce que l'opération qu'il protège ne touche à aucun autre support.
      //   Réécrire un support non capturé donnerait au retour arrière le droit
      //   d'écraser un état qui n'a pas bougé, voire plus récent.
      //
      //   ⚠️ La règle est donc : bloc DÉCLARÉ au manifeste ⇒ support rétabli ;
      //      bloc ABSENT ⇒ support NON TOUCHÉ. Le périmètre de la protection
      //      et celui du rétablissement coïncident exactement.
      // ── 1. SQLite EN PREMIER ────────────────────────────────────────────
      // L'ordre a une raison : SQLite est le seul support qui puisse échouer
      // proprement (transaction). En le traitant avant SharedPreferences, un
      // échec SQLite laisse les prefs intactes, donc l'état reste celui
      // d'avant la restauration.
      final blocSqlite = blocsCaptures.contains('sqlite_complet')
          ? _format.extraireBloc(contenu, 'sqlite_complet')
          : null;
      if (blocSqlite is Map && blocSqlite['base64'] is String) {
        final octets = base64Decode(blocSqlite['base64'] as String);
        final cheminTemp = '${instantane.chemin}.restauration.db';
        await File(cheminTemp).writeAsBytes(octets, flush: true);
        try {
          // ★ ARB-27 — C'EST UN RETOUR ARRIÈRE TECHNIQUE, ET IL LE DIT.
          //
          //   `[MESURÉ]` avant correction, cet appel ne passait pas
          //   `rollbackTechnique` : la valeur par défaut `false` s'appliquait,
          //   et les deux chemins — restauration volontaire et retour arrière
          //   — étaient indiscernables pour la politique de restauration. Le
          //   drapeau existait dans `DepotSqlite` mais AUCUN appelant de
          //   production ne le renseignait.
          //
          //   Ce que cela change concrètement : le retour arrière doit
          //   restituer l'état authentique ANTERIEUR, y compris les CURSEURS
          //   DE BALAYAGE tels qu'ils étaient. Une réinitialisation ARB-18 est
          //   une politique de RESTAURATION VOLONTAIRE : elle suppose qu'on
          //   remplace `pronostics` par un contenu venu d'ailleurs. Ici on
          //   revient à un état qui a réellement existé, avec ses propres
          //   curseurs, cohérents avec ses propres données. Les remettre à zéro
          //   créerait un état qui n'a jamais existé.
          await depot.restaurerDepuisInstantane(
            cheminTemp,
            rollbackTechnique: true,
          );
          final inv = blocSqlite['inventaire'];
          if (inv is Map) {
            eloRestaures = (inv['elo_ratings'] as num?)?.toInt() ?? 0;
          }
        } finally {
          if (await File(cheminTemp).exists()) await File(cheminTemp).delete();
        }
      }

      // ── 2. SharedPreferences ────────────────────────────────────────────
      final blocPrefs = blocsCaptures.contains('prefs_complet')
          ? _format.extraireBloc(contenu, 'prefs_complet')
          : null;
      if (blocPrefs is Map) {
        final prefs = await SharedPreferences.getInstance();
        final attendues = <String>{for (final k in blocPrefs.keys) '$k'};

        for (final e in blocPrefs.entries) {
          final valeur = ValeurPref.fromJson(e.value);
          if (valeur == null) continue;
          // ★★ TG67 : un refus du magasin (booléen faux, sans exception) doit
          //    faire ÉCHOUER le retour arrière — sinon l'état annoncé restauré
          //    diffère de l'état réel et le succès est un mensonge.
          final bool ecrite = await _magasin.ecrire(prefs, '${e.key}', valeur);
          if (!ecrite) {
            throw StateError(
                'retour arrière : écriture refusée pour la clé ${e.key}');
          }
          prefsEcrites++;
        }

        // Les clés créées APRÈS l'instantané doivent disparaître : les laisser
        // produirait un état mixte, où une part serait revenue en arrière et
        // l'autre non. C'est le seul cas de suppression légitime.
        // ★ COHÉRENCE PREFS : énumération ATOMIQUE du STOCKAGE.
        for (final cle in await PrefsCoherence.instance.toutesLesCles()) {
          if (attendues.contains(cle)) continue;
          // Les caches volatils et les clés système ne sont pas concernés : ils
          // n'existaient pas dans l'instantané parce qu'ils sont exclus par
          // conception, pas parce qu'ils ont été créés depuis.
          if (_estCleVolatile(cle)) continue;
          // ★★ TG67 : même règle pour la suppression — un refus rend le
          //    retour arrière mensonger.
          final bool retiree = await PrefsCoherence.instance.ecrire(() => prefs.remove(cle));
          if (!retiree) {
            throw StateError(
                'retour arrière : suppression refusée pour la clé $cle');
          }
          prefsSupprimees++;
        }
      }

      // ── 3. Fichiers permanents ──────────────────────────────────────────
      final blocFichiers = blocsCaptures.contains('fichiers_permanents')
          ? _format.extraireBloc(contenu, 'fichiers_permanents')
          : null;
      if (blocFichiers is Map) {
        for (final e in blocFichiers.entries) {
          final desc = e.value;
          if (desc is! Map) continue;
          final encode = desc['base64'];
          if (encode is! String) continue;
          final chemin = '$dossierBase/${e.key}';
          final cible = File(chemin);
          if (!await cible.parent.exists()) {
            await cible.parent.create(recursive: true);
          }
          await cible.writeAsBytes(base64Decode(encode), flush: true);
          // ★ ARB-43 — RESTITUTION VÉRIFIÉE, PAS SUPPOSÉE.
          //
          // `[MESURÉ]` `writeAsBytes` peut réussir sans que le contenu attendu
          // soit sur le disque (coupure, quota, système de fichiers en lecture
          // seule qui rend une écriture nulle). Annoncer un retour arrière
          // réussi dans ce cas est exactement le faux succès qu'ARB-39
          // interdit. La relecture est donc faite ici, à l'octet.
          final relu = await cible.readAsBytes();
          if (!_memesOctets(relu, base64Decode(encode))) {
            throw StateError('fichier ${e.key} non restitué à l\'identique');
          }
          fichiersRestaures++;
        }

        // ★ ARB-43 — LES FICHIERS APPARUS PENDANT LA TRANSACTION DISPARAISSENT.
        //
        // `[MESURÉ]` C'était le défaut G2 : cette boucle n'existait pas. Un
        // fichier créé pendant l'opération dans `archives/` ou `config/`
        // survivait à un retour arrière qui rendait `reussie: true`, alors que
        // le code supprimait explicitement les CLÉS de préférences apparues
        // après l'instantané pour la même raison (« les laisser produirait un
        // état mixte »). L'asymétrie rendait l'état rendu différent de l'état
        // capturé, tout en l'annonçant restauré.
        //
        // ⚠️ AUCUNE SUPPRESSION SPÉCULATIVE : on ne supprime que dans les
        //    racines DÉCLARÉES par le périmètre, et seulement ce qui n'y
        //    figurait pas. Un instantané antérieur à ARB-43 ne déclare rien
        //    (`perimetreFichiers == null`) ⇒ zéro suppression, et c'est le sens
        //    sûr : mieux vaut un état mixte déclaré qu'une donnée détruite.
        final perimetre = _perimetreDeLInstantane(contenu);
        if (perimetre != null) {
          final captures = <String>{for (final k in blocFichiers.keys) '$k'};
          final supprimes = <String>[];
          for (final racine in perimetre.keys) {
            // Garde-fou : une racine qui sortirait de `dossierBase` ferait
            // écrire/supprimer hors du stockage de l'application. Elle est
            // refusée plutôt que suivie.
            if (racine.contains('..') || racine.contains('/')) {
              throw StateError('racine de périmètre invalide : $racine');
            }
            final dossier = Directory('$dossierBase/$racine');
            if (!await dossier.exists()) continue;
            await for (final entite in dossier.list(recursive: true)) {
              if (entite is! File) continue;
              final relatif = entite.path
                  .substring(dossierBase.length + 1)
                  .replaceAll('\\', '/');
              if (captures.contains(relatif)) continue;
              // Ce fichier n'existait pas à la capture : il est apparu pendant
              // la transaction et relève du périmètre parcouru. Il est retiré
              // pour que l'état rendu soit celui de l'instantané.
              await entite.delete();
              if (await entite.exists()) {
                throw StateError('fichier apparu non supprimé : $relatif');
              }
              supprimes.add(relatif);
            }
          }
          fichiersSupprimes = supprimes.length;
        }
      }

      await depot.journaliser(
        operation: 'annulation',
        etape: 'application',
        statut: 'termine',
        detail: 'elo=$eloRestaures prefs=$prefsEcrites '
            'supprimees=$prefsSupprimees fichiers=$fichiersRestaures '
            'fichiers_supprimes=$fichiersSupprimes',
      );
      return ResultatAnnulation(
        reussie: true,
        eloRestaures: eloRestaures,
        prefsEcrites: prefsEcrites,
        prefsSupprimees: prefsSupprimees,
        fichiersRestaures: fichiersRestaures,
        fichiersSupprimes: fichiersSupprimes,
      );
    } catch (e) {
      await depot.journaliser(
        operation: 'annulation',
        etape: 'application',
        statut: 'echec',
        detail: '$e',
      );
      return ResultatAnnulation(
        reussie: false,
        eloRestaures: eloRestaures,
        prefsEcrites: prefsEcrites,
        prefsSupprimees: prefsSupprimees,
        fichiersRestaures: fichiersRestaures,
        fichiersSupprimes: fichiersSupprimes,
        erreur: '$e',
      );
    }
  }

  /// ★ ARB-43 — deux contenus d'octets sont-ils identiques ?
  ///
  /// Comparaison explicite plutôt que `listEquals` : la longueur est vérifiée
  /// d'abord, ce qui rend le coût nul sur un fichier de taille différente et
  /// évite de parcourir des mégaoctets pour rien.
  static bool _memesOctets(List<int> a, List<int> b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }

  /// ★ ARB-43 — périmètre des fichiers déclaré par un instantané, ou `null`.
  ///
  /// `null` signifie « cet instantané ne déclare pas son périmètre » — le cas
  /// de tout instantané produit avant ARB-43. Le retour arrière ne doit alors
  /// RIEN supprimer : sans périmètre, il ne peut pas distinguer un fichier
  /// apparu pendant la transaction d'un fichier extérieur au périmètre, et une
  /// suppression spéculative détruirait une donnée qui n'appartient pas à
  /// l'opération.
  ///
  /// ⚠️ Une map VIDE est traitée comme inconnue, pas comme « aucun fichier » :
  /// lue depuis un conteneur altéré, elle autoriserait sinon une suppression
  /// généralisée des racines.
  Map<String, List<String>>? _perimetreDeLInstantane(String contenu) {
    final manifeste = _format.verifier(contenu).manifeste;
    final perimetre = manifeste?.perimetreFichiers;
    if (perimetre == null || perimetre.isEmpty) return null;
    return perimetre;
  }

  /// Une clé est-elle volatile (cache reconstructible) ?
  /// Ces préfixes sont ceux que l'application régénère : ils ne font pas partie
  /// de l'instantané, et leur absence après retour arrière n'est pas une perte.
  ///
  /// ★ ARB-43 §7.8 — VÉRIFICATION D'UNE HYPOTHÈSE, ET SA RÉFUTATION.
  ///
  ///   J'avais d'abord cru devoir ajouter ici les préfixes `cache_` et `temp_`,
  ///   en m'appuyant sur le commentaire de `l.385-389`. [MESURÉ] C'était FAUX :
  ///   ce commentaire décrit l'exclusion de RÉPERTOIRES DE FICHIERS par
  ///   construction dans `_capturerFichiersPermanents` (qui ne lit que
  ///   `archives/` et `config/`), et NON des clés de préférences. Les deux
  ///   espaces de noms sont distincts : cette méthode-ci filtre des CLÉS
  ///   SharedPreferences, et `cache/` / `temp/` n'en sont pas.
  ///
  ///   Aucun ajout n'est donc fait : il aurait étendu le filtre sur une
  ///   justification fausse, ce qui aurait pu exclure à tort une clé
  ///   authentiquement persistée dont le nom commencerait par `cache_`.
  ///   L'exclusion des caches de FICHIERS est réelle, mais elle est prouvée
  ///   par `_capturerFichiersPermanents` et non par cette liste.
  bool _estCleVolatile(String cle) {
    const prefixes = <String>[
      'cache_reunions_',
      'flutter.',
      'ia_audit_cache',
      'audit_cache',
    ];
    return prefixes.any(cle.startsWith);
  }

  // ─────────────────────────────────────────────────────────────────────────
  //  CONTRÔLE DE COHÉRENCE
  // ─────────────────────────────────────────────────────────────────────────

  /// Compare l'état des supports avant et après une opération.
  ///
  /// Destiné au contrôle final d'une restauration : détecte une clé critique
  /// disparue, une table vidée, ou un écart d'inventaire. Ces écarts sont
  /// retournés, pas corrigés : c'est à l'appelant de décider.
  Future<List<String>> controlerCoherence({
    required Map<String, int> inventaireAvant,
  }) async {
    final ecarts = <String>[];
    final apres = await depot.inventaire();

    for (final e in inventaireAvant.entries) {
      final n = apres[e.key];
      if (n == null) {
        ecarts.add('table ${e.key} disparue');
        continue;
      }
      // Une baisse de volume sur une table permanente est suspecte : la
      // restauration ne supprime jamais de ligne.
      if (n < e.value) {
        ecarts.add('table ${e.key} : ${e.value} → $n lignes '
            '(${e.value - n} perdue(s))');
      }
    }

    final prefs = await SharedPreferences.getInstance();
    // ★ COHÉRENCE PREFS : contrôle lu SUR LE STOCKAGE. Sur un cache amputé
    //   par un `reload()` concurrent, une clé critique bien présente pouvait
    //   être signalée « absente » — faux écart de restauration.
    await PrefsCoherence.instance.reload();
    for (final cle in clesCritiques) {
      if (!_estCleVolatile(cle) && !prefs.containsKey(cle)) {
        // Une clé critique absente n'est pas forcément une erreur (une
        // installation neuve n'en a aucune). Elle est signalée pour que
        // l'appelant puisse décider, jamais corrigée d'office.
        ecarts.add('clé critique absente : $cle');
      }
    }
    return ecarts;
  }
}

/// Instantané couvrant les quatre supports.
class InstantaneGlobal {
  const InstantaneGlobal({
    required this.chemin,
    required this.dateCreation,
    required this.nbClefsPrefs,
    required this.nbLignesSqlite,
    required this.nbFichiers,
    required this.empreinte,
    required this.clesPrefs,
    this.inventaireAvant = const <String, int>{},
  });

  final String chemin;
  final DateTime dateCreation;
  final int nbClefsPrefs;
  final int nbLignesSqlite;
  final int nbFichiers;

  /// Empreinte globale du manifeste : identifie l'instantané lui-même.
  final String empreinte;

  /// Clés SharedPreferences présentes dans l'instantané.
  final List<String> clesPrefs;

  /// Nombre de lignes par table au moment de la capture.
  ///
  /// Conservé en mémoire pour que le contrôle de cohérence d'après
  /// restauration puisse détecter une perte, sans relire l'instantané ni
  /// dépendre d'une valeur recalculée après coup.
  final Map<String, int> inventaireAvant;

  Map<String, Object?> toJson() => <String, Object?>{
        'chemin': chemin,
        'date_creation': dateCreation.toIso8601String(),
        'nb_cles_prefs': nbClefsPrefs,
        'nb_lignes_sqlite': nbLignesSqlite,
        'nb_fichiers': nbFichiers,
        'empreinte': empreinte,
        'inventaire_avant': inventaireAvant,
      };
}
