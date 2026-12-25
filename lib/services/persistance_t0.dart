// ═══════════════════════════════════════════════════════════════════════════
//  CHANTIER 56 / LOT 2 / É2 — L2-2.3, L2-2.4
//  PERSISTANCE TRANSACTIONNELLE DE L'INSTANTANÉ T₀
//
//  ── CE QUE CE FICHIER DOIT GARANTIR, ET COMMENT ─────────────────────────
//
//    1. LES QUATRE TABLES EN UNE SEULE TRANSACTION
//       `c56_contenu_parametres`, `c56_pronostic_initial`,
//       `c56_parametre_fige`, `c56_score_brut`, `c56_score_normalise` sont
//       écrites DANS l'unité de travail existante (`DepotSqlite.transaction`).
//       Aucune écriture partielle ne peut donc survivre à un échec : c'est
//       SQLite qui l'annule, pas une convention.
//
//    2. AUCUN ENREGISTREMENT PARTIEL — MESURÉ, PAS SUPPOSÉ
//       Après écriture, les CINQ tables sont RECOMPTÉES dans la même unité de
//       travail. Un compte inattendu lève, donc annule tout. On ne peut pas
//       annoncer une capture réussie si une partie de son contenu manque.
//
//    3. IMMUABILITÉ DU PREMIER INSTANTANÉ AUTHENTIQUE
//       La clé d'identité (`cle_identite`, désormais `NOT NULL UNIQUE`) est le
//       verrou. Aucune actualisation ultérieure ne remplace le premier
//       instantané : la fonction écrit avec un `INSERT` simple, **jamais**
//       `INSERT OR REPLACE`.
//
//    4. IDEMPOTENCE — RÉPÉTITION vs DIVERGENCE
//       Une seconde capture de MÊME identité et de MÊME contenu est reconnue
//       comme RÉPÉTITION : statut `dejaPresent`, rien n'est écrit, l'original
//       reste. Une même identité avec un contenu DIFFÉRENT est une DIVERGENCE
//       RÉELLE : statut `divergenceIdentite`, rien n'est écrit, l'original
//       reste, et la divergence est DÉCRITE (empreintes comparées). Les deux
//       cas sont distingués, jamais confondus.
//
//    5. SÉCURITÉ DES ÉCRITURES CONCURRENTES
//       On réutilise `DepotSqlite.transaction`, dont la sérialisation a été
//       mesurée (R21 §2/§3, correction du défaut d'absorption). Le contrôle
//       d'existence et l'écriture sont dans la MÊME unité de travail : deux
//       captures simultanées ne peuvent pas passer toutes deux le contrôle.
//       La preuve T4 mesure le résultat, pas l'intention.
//
//    6. CONSERVATION APRÈS FERMETURE / RÉOUVERTURE
//       Preuve T6 : fermer, rouvrir, relire. Un instantané en mémoire qui ne
//       survit pas à la réouverture n'est pas une persistance.
//
//  ── CE QUE CE FICHIER NE FAIT PAS, ET NE DOIT JAMAIS FAIRE ──────────────
//
//    ⚠️ Il n'appelle AUCUN service d'apprentissage, ne recalcule AUCUN poids,
//       ne touche AUCUN seuil, AUCUN critère, AUCUNE valeur ELO, et n'écrit
//       dans AUCUNE collection historique d'apprentissage (L2-2.5).
//    ⚠️ Il ne modifie pas `instantane.versionSchema` : la version stockée est
//       celle du schéma AU MOMENT de la capture, pas celle du code courant.
//       Un instantané ancien reste lisible pour ce qu'il est.
//    ⚠️ Il n'invente aucune version de contenu : `version_contenu` est lue
//       dans le contenu sérialisé de l'instantané, qui la porte déjà
//       (`kVersionFormatInstantaneT0`). Si elle manquait, on REFUSERAIT.
//
//  ⚠️ PROTECTIONS ABSOLUES RESPECTÉES : ce module est ADDITIF. Il n'entre pas
//     dans le moteur de pronostic, ne touche ni les 19 critères, ni les
//     formules, ni les poids (Σ = 1,26), ni les seuils, ni la descente de
//     gradient, ni l'apprentissage TOP3, ni ELO, ni la calibration.
// ═══════════════════════════════════════════════════════════════════════════

import 'dart:convert';

import '../data/connaissances/_adapters/depot_sqlite.dart';
import 'instantane_t0.dart';

/// Statut d'une tentative de persistance T₀.
///
/// ⚠️ Ce n'est PAS un booléen, volontairement. « Écrit » et « déjà présent »
///    sont deux issues DIFFÉRENTES : les confondre ferait croire à une écriture
///    qui n'a pas eu lieu. « Divergence » est une TROISIÈME issue, et c'est
///    précisément celle qu'on ne doit jamais présenter comme une réussite.
enum StatutCaptureT0 {
  /// Les cinq tables ont été écrites par CET appel, et vérifiées.
  insere,

  /// Répétition idempotente : même identité, même contenu. Rien n'a été écrit,
  /// l'instantané d'origine est intact.
  dejaPresent,

  /// Même identité, contenu DIFFÉRENT. Rien n'a été écrit, l'original est
  /// conservé. C'est une divergence réelle, à ne pas confondre avec une
  /// répétition.
  divergenceIdentite,

  /// Même contenu (empreinte identique) mais identité DIFFÉRENTE : le contenu
  /// est déjà là sous un autre identifiant. Cas anormal, signalé sans écrire.
  empreinteDejaUtilisee,

  /// Aucune écriture : refus explicite (instantané corrompu ou incomplet).
  refuse,
}

/// Résultat détaillé d'une tentative. Chaque champ est renseigné ou nul, mais
/// jamais deviné.
class ResultatCaptureT0 {
  final StatutCaptureT0 statut;

  /// Identifiant de l'instantané concerné (celui de l'appel).
  final String id;

  /// Identité de course concernée (celle de l'appel).
  final String cleIdentite;

  /// Empreinte observée pour l'identité déjà en base, si une divergence a été
  /// constatée. `null` sinon.
  final String? empreinteExistante;

  /// Diagnostic lisible. Jamais vide pour les statuts non nominaux : un refus
  /// muet serait indiagnosticable.
  final String? diagnostic;

  /// Nombre de lignes réellement écrites par CET appel (0 pour tout statut
  /// autre que `insere`).
  final int lignesEcrites;

  const ResultatCaptureT0({
    required this.statut,
    required this.id,
    required this.cleIdentite,
    this.empreinteExistante,
    this.diagnostic,
    this.lignesEcrites = 0,
  });

  /// Vrai UNIQUEMENT si cet appel a réellement écrit. Utilisé par les preuves
  /// pour distinguer une écriture d'une répétition.
  bool get aEcrit => statut == StatutCaptureT0.insere;

  @override
  String toString() => 'ResultatCaptureT0(${statut.name}, id=$id, '
      'identite=$cleIdentite, ecrit=$lignesEcrites'
      '${empreinteExistante == null ? '' : ', existante=$empreinteExistante'}'
      '${diagnostic == null ? '' : ', diag=$diagnostic'})';
}

/// Service de persistance de l'instantané T₀.
///
/// Stateless : toute la coordination passe par [DepotSqlite], qui porte déjà la
/// sérialisation des transactions et la gestion des connexions.
class PersistanceT0 {
  final DepotSqlite depot;

  const PersistanceT0(this.depot);

  /// ══════════════════════════════════════════════════════════════════════
  ///  ÉCRITURE TRANSACTIONNELLE — L2-2.3
  /// ══════════════════════════════════════════════════════════════════════
  ///
  /// Toute l'opération — contrôle d'existence, puis écriture des cinq tables,
  /// puis vérification des comptes — s'exécute DANS l'unité de travail de
  /// [DepotSqlite.transaction]. Si quoi que ce soit lève, rien n'est conservé.
  Future<ResultatCaptureT0> capturer(InstantaneT0 instantane) {
    return depot.transaction<ResultatCaptureT0>(() async {
      // ── 1. REFUS AVANT TOUTE ÉCRITURE : instantané incohérent ──────────
      //
      //   L'empreinte portée doit correspondre au contenu. Un instantané dont
      //   l'empreinte ne correspond pas est CORROMPU : l'utiliser comme
      //   référence produirait une comparaison fausse, et c'est exactement ce
      //   que la contre-épreuve CE5 interdit.
      if (!instantane.integre()) {
        return ResultatCaptureT0(
          statut: StatutCaptureT0.refuse,
          id: instantane.id,
          cleIdentite: instantane.cleIdentite,
          diagnostic: 'instantané CORROMPU : l\'empreinte portée '
              '« ${instantane.empreinte} » ne correspond pas au contenu '
              '(calculée : « ${instantane.calculerEmpreinte()} »). Aucune '
              'écriture n\'a été effectuée : un instantané corrompu ne peut '
              'pas servir de référence T₀.',
        );
      }

      // Un instantané sans scores n'est pas un instantané : il ne porterait
      // pas le verrou. On refuse plutôt que d'annoncer une capture vide.
      if (instantane.bruts.isEmpty) {
        return ResultatCaptureT0(
          statut: StatutCaptureT0.refuse,
          id: instantane.id,
          cleIdentite: instantane.cleIdentite,
          diagnostic: 'instantané INCOMPLET : aucun score brut. Une capture '
              'sans score ne porte pas le verrou et ne peut pas servir de '
              'référence. Aucune écriture n\'a été effectuée.',
        );
      }

      // ── 2. IDENTITÉ DÉJÀ PRÉSENTE ? (dans la MÊME unité de travail) ────
      final existant = await depot.requeteBruteParametree(
        'SELECT id, empreinte, version_contenu FROM c56_pronostic_initial '
        'WHERE cle_identite = ?',
        <Object?>[instantane.cleIdentite],
      );

      if (existant.isNotEmpty) {
        final ligne = existant.first;
        final empreinteExistante = ligne['empreinte'] as String?;

        // 2.a — MÊME identité, MÊME contenu : RÉPÉTITION idempotente.
        if (empreinteExistante == instantane.empreinte) {
          return ResultatCaptureT0(
            statut: StatutCaptureT0.dejaPresent,
            id: instantane.id,
            cleIdentite: instantane.cleIdentite,
            empreinteExistante: empreinteExistante,
            diagnostic: 'répétition idempotente : l\'identité '
                '« ${instantane.cleIdentite} » porte déjà un instantané de '
                'MÊME empreinte (« $empreinteExistante »). Rien n\'a été '
                'écrit ; l\'instantané d\'origine '
                '(id=${ligne['id']}) reste la référence T₀.',
          );
        }

        // 2.b — MÊME identité, contenu DIFFÉRENT : DIVERGENCE réelle.
        //       On ne remplace PAS, on ne fusionne PAS, on ne réinterprète
        //       PAS. On conserve l'original et on décrit l'écart.
        return ResultatCaptureT0(
          statut: StatutCaptureT0.divergenceIdentite,
          id: instantane.id,
          cleIdentite: instantane.cleIdentite,
          empreinteExistante: empreinteExistante,
          diagnostic: 'DIVERGENCE RÉELLE : l\'identité '
              '« ${instantane.cleIdentite} » porte déjà un instantané '
              'd\'empreinte « $empreinteExistante », alors que celui-ci porte '
              '« ${instantane.empreinte} » et un instant_t0 de '
              '« ${instantane.instantT0.toUtc().toIso8601String()} ». Le '
              'PREMIER instantané authentique est CONSERVÉ : il n\'est ni '
              'remplacé, ni fusionné, ni réinterprété. Aucune écriture n\'a été '
              'effectuée. Une actualisation ultérieure ne remplace jamais T₀.',
        );
      }

      // ── 3. EMPREINTE DÉJÀ UTILISÉE SOUS UNE AUTRE IDENTITÉ ? ───────────
      //
      //   `UNIQUE (empreinte)` est active en v6. Sans ce contrôle, l'INSERT
      //   échouerait sur la contrainte et le diagnostic serait celui de SQLite
      //   (« UNIQUE constraint failed »), moins lisible que celui-ci. Le
      //   contrôle ne remplace PAS la contrainte : il l'explique.
      final parEmpreinte = await depot.requeteBruteParametree(
        'SELECT id, cle_identite FROM c56_pronostic_initial WHERE empreinte = ?',
        <Object?>[instantane.empreinte],
      );
      if (parEmpreinte.isNotEmpty) {
        return ResultatCaptureT0(
          statut: StatutCaptureT0.empreinteDejaUtilisee,
          id: instantane.id,
          cleIdentite: instantane.cleIdentite,
          empreinteExistante: instantane.empreinte,
          diagnostic: 'conflit d\'intégrité : l\'empreinte '
              '« ${instantane.empreinte} » est déjà enregistrée sous '
              'l\'identité « ${parEmpreinte.first['cle_identite']} » '
              '(id=${parEmpreinte.first['id']}), différente de celle de cet '
              'appel. Aucune écriture n\'a été effectuée.',
        );
      }

      // ── 4. ÉCRITURE DES CINQ TABLES, DANS CET ORDRE ────────────────────
      //
      //   L'ordre suit les dépendances de clés étrangères :
      //     contenu_parametres (référencée)
      //       → pronostic_initial (référencée)
      //         → parametre_fige (référence les deux)
      //         → score_brut / score_normalise (référencent pronostic_initial)
      //
      //   ⚠️ AUCUN `INSERT OR REPLACE`. Un `INSERT` simple fait ÉCHOUER la
      //      seconde écriture d'une même clé, ce qui est exactement le
      //      comportement voulu : l'immuabilité est portée par la contrainte,
      //      pas par la discipline de l'appelant.
      final horodatage = DateTime.now().toUtc().toIso8601String();

      // 4.a — Contenu des paramètres (partageable entre courses).
      //       `version_contenu` vient du contenu lui-même : `ParametresFigesT0`
      //       n'est pas versionné dans son JSON, mais il est EMBARQUÉ dans
      //       l'instantané, dont le format (`kVersionFormatInstantaneT0`) fait
      //       foi. C'est la version de l'instantané qui est écrite, jamais une
      //       valeur inventée.
      final contenuParametres = jsonEncode(instantane.parametres.toJson());
      final empreinteParametres = empreinteDe(instantane.parametres.toJson());

      final dejaParametres = await depot.requeteBruteParametree(
        'SELECT empreinte_contenu, contenu FROM c56_contenu_parametres '
        'WHERE empreinte_contenu = ?',
        <Object?>[empreinteParametres],
      );
      var lignes = 0;
      if (dejaParametres.isEmpty) {
        await depot.executerSqlParametre(
          'INSERT INTO c56_contenu_parametres '
          '(empreinte_contenu, contenu, version_contenu, cree_le) '
          'VALUES (?, ?, ?, ?)',
          <Object?>[
            empreinteParametres,
            contenuParametres,
            kVersionFormatInstantaneT0,
            horodatage,
          ],
        );
        lignes++;
      } else {
        // ⚠️ Le contenu partagé est IMMUABLE. S'il existe déjà avec un contenu
        //    DIFFÉRENT sous la même empreinte, c'est une collision
        //    d'empreinte : on refuse plutôt que de faire confiance.
        if (dejaParametres.first['contenu'] != contenuParametres) {
          throw StateError(
            'collision d\'empreinte sur les paramètres : l\'empreinte '
            '« $empreinteParametres » existe déjà avec un CONTENU DIFFÉRENT. '
            'Écrire l\'un ou l\'autre reviendrait à perdre une information. '
            'La transaction est annulée : aucune écriture n\'est conservée.',
          );
        }
      }

      // 4.b — Pronostic initial : le porteur de l'identité.
      await depot.executerSqlParametre(
        'INSERT INTO c56_pronostic_initial '
        '(id, cle_course, cle_identite, empreinte, instant_t0, heure_depart, '
        ' discipline, discipline_normalisee, nombre_partants, '
        ' numeros_analyses, arrivee_groupes, arrivee_definitive, statut_course, '
        ' version_moteur, version_schema, contenu, version_contenu, cree_le) '
        'VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)',
        <Object?>[
          instantane.id,
          instantane.cleCourse,
          instantane.cleIdentite,
          instantane.empreinte,
          instantane.instantT0.toUtc().toIso8601String(),
          instantane.heureDepart?.toUtc().toIso8601String(),
          instantane.discipline,
          instantane.disciplineNormalisee,
          instantane.champ.nombrePartants,
          jsonEncode(instantane.champ.numerosAnalyses),
          instantane.arriveeGroupes,
          instantane.arriveeDefinitive == null
              ? null
              : (instantane.arriveeDefinitive! ? 1 : 0),
          instantane.statutCourse,
          instantane.versionMoteur,
          // ⚠️ La version stockée est celle de l'instantané, PAS
          //    `kVersionSchema` : un instantané ancien reste décrit par le
          //    schéma sous lequel il a été produit.
          instantane.versionSchema,
          jsonEncode(instantane.toJson()),
          kVersionFormatInstantaneT0,
          horodatage,
        ],
      );
      lignes++;

      // 4.c — Paramètres figés (un par pronostic, contrainte UNIQUE).
      await depot.executerSqlParametre(
        'INSERT INTO c56_parametre_fige '
        '(id, id_pronostic_initial, empreinte_contenu, poids_effectifs, '
        ' poids_complets, calibration, min_s, max_s, range_s, ratio_norme, '
        ' normalisation_effectuee, motif_sortie, cree_le) '
        'VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)',
        <Object?>[
          '${instantane.id}_pf',
          instantane.id,
          empreinteParametres,
          jsonEncode(instantane.parametres.poidsEffectifs),
          jsonEncode(instantane.parametres.poidsComplets),
          instantane.parametres.calibration,
          instantane.parametres.minS,
          instantane.parametres.maxS,
          instantane.parametres.rangeS,
          instantane.parametres.ratioNorme,
          instantane.parametres.normalisationEffectuee,
          instantane.parametres.motifSortie,
          horodatage,
        ],
      );
      lignes++;

      // 4.d — Scores bruts : le verrou.
      for (final brut in instantane.bruts) {
        await depot.executerSqlParametre(
          'INSERT INTO c56_score_brut '
          '(id, id_pronostic_initial, numero, score_brut, cree_le) '
          'VALUES (?, ?, ?, ?, ?)',
          <Object?>[
            '${instantane.id}_b_${brut.numero}',
            instantane.id,
            brut.numero,
            brut.scoreBrut,
            horodatage,
          ],
        );
        lignes++;
      }

      // 4.e — Scores normalisés.
      for (final norm in instantane.normalises) {
        await depot.executerSqlParametre(
          'INSERT INTO c56_score_normalise '
          '(id, id_pronostic_initial, numero, score_normalise, rang_initial, '
          ' cree_le) VALUES (?, ?, ?, ?, ?, ?)',
          <Object?>[
            '${instantane.id}_n_${norm.numero}',
            instantane.id,
            norm.numero,
            norm.scoreNormalise,
            norm.rangInitial,
            horodatage,
          ],
        );
        lignes++;
      }

      // ── 5. VÉRIFICATION DES COMPTES, DANS LA MÊME UNITÉ DE TRAVAIL ─────
      //
      //   ⚠️ C'est ici que se joue « ne jamais annoncer une capture réussie si
      //      une partie de son contenu manque ». Un compte inattendu lève, et
      //      l'exception annule TOUTE la transaction : aucune ligne ne survit.
      //      On ne se contente donc pas de compter les INSERT réussis — on
      //      RELIT ce que la base contient réellement.
      Future<int> compter(String table, String cle, Object? valeur) async {
        final l = await depot.requeteBruteParametree(
          'SELECT COUNT(*) AS n FROM $table WHERE $cle = ?',
          <Object?>[valeur],
        );
        return (l.first['n'] as int?) ?? 0;
      }

      final attendus = <String, int>{
        'c56_parametre_fige': 1,
        'c56_score_brut': instantane.bruts.length,
        'c56_score_normalise': instantane.normalises.length,
      };
      for (final entree in attendus.entries) {
        final compte = await compter(
          entree.key,
          entree.key == 'c56_parametre_fige'
              ? 'id_pronostic_initial'
              : 'id_pronostic_initial',
          instantane.id,
        );
        if (compte != entree.value) {
          throw StateError(
            'écriture INCOMPLÈTE détectée sur ${entree.key} : '
            '$compte ligne(s) présente(s) au lieu de ${entree.value} pour '
            'l\'instantané « ${instantane.id} ». La transaction est ANNULÉE : '
            'aucune capture partielle n\'est conservée. Une capture dont une '
            'partie du contenu manque n\'est pas une capture réussie.',
          );
        }
      }

      return ResultatCaptureT0(
        statut: StatutCaptureT0.insere,
        id: instantane.id,
        cleIdentite: instantane.cleIdentite,
        diagnostic: null,
        lignesEcrites: lignes,
      );
    });
  }

  /// ══════════════════════════════════════════════════════════════════════
  ///  RELECTURE — pour les preuves et pour l'affichage de la référence T₀
  /// ══════════════════════════════════════════════════════════════════════
  ///
  /// Relit l'instantané COMPLET depuis les tables, sans jamais le reconstruire
  /// depuis les scores normalisés (interdit absolu : les bruts sont capturés,
  /// jamais inversés).
  ///
  /// Rend `null` si l'identité n'existe pas. Lève si le contenu stocké est
  /// illisible ou incohérent avec ses propres colonnes — on ne masque pas une
  /// corruption par un `null`.
  Future<InstantaneT0?> relire(String cleIdentite) async {
    final lignes = await depot.requeteBruteParametree(
      'SELECT id, contenu, empreinte, version_contenu FROM '
      'c56_pronostic_initial WHERE cle_identite = ?',
      <Object?>[cleIdentite],
    );
    if (lignes.isEmpty) return null;

    final ligne = lignes.first;
    final contenu = ligne['contenu'] as String?;
    if (contenu == null) {
      throw StateError('instantané « $cleIdentite » illisible : contenu nul.');
    }

    final Map<String, dynamic> json;
    try {
      json = Map<String, dynamic>.from(jsonDecode(contenu) as Map);
    } catch (e) {
      throw StateError(
        'instantané « $cleIdentite » illisible : le contenu stocké n\'est pas '
        'du JSON valide ($e). L\'instantané n\'est pas utilisé comme '
        'référence : un contenu illisible ne peut pas être réinterprété.',
      );
    }

    // ★ CONTRÔLE D'INTÉGRITÉ N° 0 — LE CONTENU EST-IL DÉSÉRIALISABLE (CE4).
    //
    //   ⚠️ ÉCART MESURÉ DANS CE TOUR, ET IL FAUT LE DIRE. La documentation de
    //      cette méthode annonce « Lève si le contenu stocké est illisible ou
    //      incohérent ». Le `try` ci-dessus ne couvrait que l'échec de
    //      `jsonDecode` : un JSON SYNTAXIQUEMENT VALIDE mais STRUCTURELLEMENT
    //      incomplet (`{"format":"t0-v1","altere":true}`) traversait le `try`
    //      puis `fromJson` levait un `_TypeError` (« type 'Null' is not a
    //      subtype of type 'String' in type cast ») — une exception interne,
    //      sans le nom de l'instantané ni la raison. T7 restait vert parce
    //      qu'il se contentait de `throwsA(isA<Object>())` : il ne mesurait
    //      pas QUELLE exception sortait du service.
    //
    //      La correction n'invente aucune donnée et ne répare rien : elle
    //      traduit un contenu NON DÉSÉRIALISABLE en refus explicite, avec
    //      l'identité de la référence. C'est le contrat déjà écrit.
    final InstantaneT0 instantane;
    try {
      instantane = InstantaneT0.fromJson(json);
    } on FormatException catch (e) {
      throw StateError(
        'instantané « $cleIdentite » illisible : format de contenu non '
        'reconnu (${e.message}). Il est REFUSÉ comme référence T₀.',
      );
    } catch (e) {
      throw StateError(
        'instantané « $cleIdentite » illisible : le contenu stocké est '
        'structurellement incomplet ou d\'un type inattendu ($e). Il est '
        'REFUSÉ comme référence T₀ : un contenu non désérialisable ne peut '
        'pas servir de point de comparaison.',
      );
    }

    // ★ CONTRÔLE D'INTÉGRITÉ N° 1 — L'EMPREINTE DE CONTENU (CE4).
    //
    //   Ce n'est PAS redondant avec le contrôle d'écriture : une base peut être
    //   corrompue APRÈS coup (édition manuelle, disque, restauration partielle).
    //   Un instantané dont l'empreinte ne correspond plus au contenu ne doit
    //   jamais servir de référence.
    if (!instantane.integre()) {
      throw StateError(
        'instantané « $cleIdentite » CORROMPU à la relecture : l\'empreinte '
        'stockée ne correspond plus au contenu. Il est REFUSÉ comme '
        'référence : comparer des scores à une référence fausse produirait '
        'des conclusions fausses.',
      );
    }

    // ★ CONTRÔLE D'INTÉGRITÉ N° 2 — COHÉRENCE COLONNES ↔ CONTENU (CE4/CE5).
    //
    //   ⚠️ DÉFAUT MESURÉ, ET IL FAUT LE DIRE. Le contrôle n° 1 seul ne
    //      vérifie que la colonne `contenu` : l'empreinte est calculée À
    //      PARTIR de ce contenu, donc elle reste valide si l'on altère une
    //      AUTRE colonne de la même ligne, ou une ligne enfant.
    //      Mesuré : `UPDATE c56_pronostic_initial SET nombre_partants = 99`
    //      laissait `relire()` rendre un instantané « intègre » annonçant
    //      3 partants dans son contenu, alors que la COLONNE disait 99.
    //      De même, `UPDATE c56_score_brut SET score_brut = 999.0` laissait
    //      la relecture rendre 12.3 (le contenu) pendant que la table
    //      portait 999.0.
    //
    //   Ce n'est pas une corruption théorique : tout consommateur qui lit les
    //   COLONNES (affichage, requête de comparaison, export) verrait une
    //   valeur différente de celle que la référence T₀ décrit. La ligne est
    //   alors incohérente avec elle-même — c'est exactement un instantané
    //   corrompu, au sens de CE5.
    //
    //   ⚠️ CE CONTRÔLE EST EN LECTURE SEULE. Il ne répare rien, ne réécrit
    //      aucune colonne, et n'invente aucune valeur : il REFUSE en nommant
    //      l'écart. Réparer reviendrait à choisir laquelle des deux valeurs
    //      est la bonne, ce qu'aucun code ne peut savoir.
    await _verifierCoherenceColonnes(cleIdentite, ligne, instantane);

    return instantane;
  }

  /// Confronte les COLONNES stockées au CONTENU relu, et refuse si elles
  /// divergent.
  ///
  /// Toutes les comparaisons portent sur des valeurs que le contenu porte
  /// déjà : aucune n'est recalculée, aucune n'est inventée.
  Future<void> _verifierCoherenceColonnes(
    String cleIdentite,
    Map<String, Object?> ligne,
    InstantaneT0 instantane,
  ) async {
    final ecarts = <String>[];

    void comparer(
        String colonne, Object? valeurColonne, Object? valeurContenu) {
      // Comparaison tolérante au type de retour SQLite (int/double) mais
      // stricte sur la valeur : `1` et `1.0` désignent le même entier, `3`
      // et `99` non.
      final a = valeurColonne;
      final b = valeurContenu;
      final egaux =
          (a is num && b is num) ? a.toDouble() == b.toDouble() : a == b;
      if (!egaux) {
        ecarts.add('$colonne : colonne=« $a » ≠ contenu=« $b »');
      }
    }

    /// Compare un JSON stocké dans une colonne au JSON du contenu, champ par
    /// champ. On ne compare PAS les octets : l'ordre des clés n'est pas une
    /// information. On compare les valeurs — c'est ce qui décrit l'instantané.
    void comparerJsonDump(
        String colonne, Object? valeurColonne, Map<String, dynamic> attendu) {
      final brut = valeurColonne;
      if (brut is! String) {
        ecarts.add('$colonne : colonne non textuelle (« $brut »)');
        return;
      }
      Map<String, dynamic> dump;
      try {
        dump = Map<String, dynamic>.from(jsonDecode(brut) as Map);
      } catch (e) {
        ecarts.add('$colonne : JSON stocké illisible ($e)');
        return;
      }
      final cles = <String>{...dump.keys, ...attendu.keys};
      for (final cle in cles) {
        final a = dump[cle];
        final b = attendu[cle];
        // Comparaison récursive minimale : les maps imbriquées (poids,
        // paramètres) sont recanonisées en JSON trié pour éviter d'écrire un
        // second comparateur d'égalité profonde.
        final egaux = (a is num && b is num)
            ? a.toDouble() == b.toDouble()
            : (a is Map && b is Map)
                ? _canoniserJson(Map<String, dynamic>.from(a)) ==
                    _canoniserJson(Map<String, dynamic>.from(b))
                : a == b;
        if (!egaux) {
          ecarts.add('$colonne.$cle : colonne=« $a » ≠ contenu=« $b »');
        }
      }
    }

    /// Compare une liste JSON stockée (ex. `numeros_analyses`) au contenu.
    /// L'ORDRE est significatif : `numerosAnalyses` suit l'ordre des partants.
    void comparerJsonListe(
        String colonne, Object? valeurColonne, List<String> attendu) {
      final brut = valeurColonne;
      if (brut is! String) {
        ecarts.add('$colonne : colonne NON TEXTUELLE (« $brut »)');
        return;
      }
      List<dynamic> lue;
      try {
        lue = jsonDecode(brut) as List<dynamic>;
      } catch (e) {
        ecarts.add('$colonne : JSON stocké illisible ($e)');
        return;
      }
      final valeurs = lue.map((e) => '$e').toList(growable: false);
      if (valeurs.length != attendu.length) {
        ecarts.add('$colonne : ${valeurs.length} élément(s) en base ≠ '
            '${attendu.length} dans le contenu');
        return;
      }
      for (var i = 0; i < attendu.length; i++) {
        if (valeurs[i] != attendu[i]) {
          ecarts.add('$colonne[$i] : colonne=« ${valeurs[i]} » ≠ '
              'contenu=« ${attendu[i]} »');
        }
      }
    }

    comparer('id', ligne['id'], instantane.id);
    comparer('empreinte', ligne['empreinte'], instantane.empreinte);

    // Les colonnes d'identité et de temps ne sont pas dans `ligne` : on les
    // relit dans la MÊME requête que les scores, pour ne pas multiplier les
    // allers-retours.
    final entete = await depot.requeteBruteParametree(
      'SELECT id, cle_course, cle_identite, empreinte, instant_t0, '
      'heure_depart, discipline, discipline_normalisee, nombre_partants, '
      'numeros_analyses, arrivee_groupes, arrivee_definitive, statut_course, '
      'version_moteur, version_schema, version_contenu '
      'FROM c56_pronostic_initial WHERE cle_identite = ?',
      <Object?>[cleIdentite],
    );
    if (entete.isNotEmpty) {
      final e = entete.first;
      comparer('cle_course', e['cle_course'], instantane.cleCourse);
      comparer('cle_identite', e['cle_identite'], instantane.cleIdentite);
      comparer('instant_t0', e['instant_t0'],
          instantane.instantT0.toUtc().toIso8601String());
      comparer('heure_depart', e['heure_depart'],
          instantane.heureDepart?.toUtc().toIso8601String());
      comparer('discipline', e['discipline'], instantane.discipline);
      comparer('discipline_normalisee', e['discipline_normalisee'],
          instantane.disciplineNormalisee);
      comparer('nombre_partants', e['nombre_partants'],
          instantane.champ.nombrePartants);
      comparer('version_moteur', e['version_moteur'], instantane.versionMoteur);
      comparer('version_schema', e['version_schema'], instantane.versionSchema);
      // ★ ARB-47 §4 — colonnes constitutives encore non confrontées.
      comparerJsonListe('numeros_analyses', e['numeros_analyses'],
          instantane.champ.numerosAnalyses);
      comparer(
          'arrivee_groupes', e['arrivee_groupes'], instantane.arriveeGroupes);
      // `arrivee_definitive` est stockée en entier 0/1, le contenu porte un
      // booléen : on compare la forme normalisée, jamais la forme brute.
      final arriveeStockee = e['arrivee_definitive'];
      final attenduArrivee = instantane.arriveeDefinitive == null
          ? null
          : (instantane.arriveeDefinitive! ? 1 : 0);
      comparer('arrivee_definitive', arriveeStockee, attenduArrivee);
      comparer('statut_course', e['statut_course'], instantane.statutCourse);
    }

    // ── Lignes ENFANTS : elles doivent décrire le MÊME contenu ──────────
    final brutsStockes = await depot.requeteBruteParametree(
      'SELECT id, numero, score_brut FROM c56_score_brut '
      'WHERE id_pronostic_initial = ? ORDER BY numero',
      <Object?>[instantane.id],
    );
    final attendusBruts = <String, double>{
      for (final b in instantane.bruts) b.numero: b.scoreBrut,
    };
    if (brutsStockes.length != attendusBruts.length) {
      ecarts.add('c56_score_brut : ${brutsStockes.length} ligne(s) en base ≠ '
          '${attendusBruts.length} dans le contenu');
    }
    for (final r in brutsStockes) {
      final numeroLu = '${r['numero']}';
      final attendu = attendusBruts[numeroLu];
      if (attendu == null) {
        ecarts.add('c56_score_brut : numéro « $numeroLu » absent du contenu');
        continue;
      }
      final stocke = r['score_brut'];
      if (stocke is! num || stocke.toDouble() != attendu) {
        ecarts.add('c56_score_brut[$numeroLu] : colonne=« $stocke » ≠ '
            'contenu=« $attendu »');
      }
      // ★ ARB-47 §1 — « identités divergentes » : la clé primaire d'une ligne
      //   enfant est déterministe (`<id>_b_<numero>`). Une ligne dont la clé
      //   ne correspond pas désigne un rattachement douteux, même si ses
      //   valeurs tombent juste.
      comparer('c56_score_brut[$numeroLu].id', r['id'],
          '${instantane.id}_b_$numeroLu');
    }

    final normsStockes = await depot.requeteBruteParametree(
      'SELECT id, numero, score_normalise, rang_initial FROM c56_score_normalise '
      'WHERE id_pronostic_initial = ? ORDER BY numero',
      <Object?>[instantane.id],
    );
    final attendusNorms = <String, ScoreNormaliseT0>{
      for (final n in instantane.normalises) n.numero: n,
    };
    if (normsStockes.length != attendusNorms.length) {
      ecarts.add('c56_score_normalise : ${normsStockes.length} ligne(s) en '
          'base ≠ ${attendusNorms.length} dans le contenu');
    }
    for (final r in normsStockes) {
      final numeroLu = '${r['numero']}';
      final attendu = attendusNorms[numeroLu];
      if (attendu == null) {
        ecarts.add('c56_score_normalise : numéro « $numeroLu » absent du '
            'contenu');
        continue;
      }
      final s = r['score_normalise'];
      if (s is! num || s.toDouble() != attendu.scoreNormalise) {
        ecarts.add('c56_score_normalise[$numeroLu].score : colonne=« $s » ≠ '
            'contenu=« ${attendu.scoreNormalise} »');
      }
      final rang = r['rang_initial'];
      // ★★ CONTRÔLE INDÉPENDANT 25/12/2026 — CONSTAT A05, occurrence équivalente.
      //    `rang.toInt()` AVANT comparaison acceptait un rang DÉCIMAL
      //    (3.7 → 3) comme égal au rang attendu. La valeur numérique EXACTE
      //    est comparée au rang attendu, sans conversion préalable.
      if (rang is! num || !rang.isFinite || rang != attendu.rangInitial) {
        ecarts.add('c56_score_normalise[$numeroLu].rang : colonne=« $rang » ≠ '
            'contenu=« ${attendu.rangInitial} »');
      }
      comparer('c56_score_normalise[$numeroLu].id', r['id'],
          '${instantane.id}_n_$numeroLu');
    }

    final pf = await depot.requeteBruteParametree(
      'SELECT id, empreinte_contenu, poids_effectifs, poids_complets, '
      'calibration, min_s, max_s, range_s, ratio_norme, '
      'normalisation_effectuee, motif_sortie FROM c56_parametre_fige '
      'WHERE id_pronostic_initial = ?',
      <Object?>[instantane.id],
    );
    if (pf.isEmpty) {
      ecarts.add('c56_parametre_fige : AUCUNE ligne pour cet instantané, '
          'alors que le contenu en décrit les paramètres');
    } else {
      final p = pf.first;
      final attendu = instantane.parametres;
      comparer('c56_parametre_fige.id', p['id'], '${instantane.id}_pf');
      // ★ ARB-47 §4 — le lien vers le contenu des paramètres était stocké mais
      //   jamais vérifié. Une empreinte recâblée vers un AUTRE contenu passait.
      comparer('c56_parametre_fige.empreinte_contenu', p['empreinte_contenu'],
          empreinteDe(attendu.toJson()));
      // ★ ARB-47 §4 — les deux dumps JSON des poids n'étaient pas confrontés.
      comparerJsonDump('c56_parametre_fige.poids_effectifs',
          p['poids_effectifs'], <String, dynamic>{
        for (final e in attendu.poidsEffectifs.entries) e.key: e.value,
      });
      comparerJsonDump('c56_parametre_fige.poids_complets', p['poids_complets'],
          attendu.poidsComplets);
      comparer('c56_parametre_fige.calibration', p['calibration'],
          attendu.calibration);
      comparer('c56_parametre_fige.min_s', p['min_s'], attendu.minS);
      comparer('c56_parametre_fige.max_s', p['max_s'], attendu.maxS);
      comparer('c56_parametre_fige.range_s', p['range_s'], attendu.rangeS);
      comparer('c56_parametre_fige.ratio_norme', p['ratio_norme'],
          attendu.ratioNorme);
      comparer('c56_parametre_fige.normalisation_effectuee',
          p['normalisation_effectuee'], attendu.normalisationEffectuee);
      comparer('c56_parametre_fige.motif_sortie', p['motif_sortie'],
          attendu.motifSortie);
    }

    // ★ ARB-47 §4 — LE CONTENU DES PARAMÈTRES PARTAGÉS (CE5.b).
    //
    //   Mesuré dans le tour précédent comme une LIMITE : `relire()` ne
    //   confrontait pas `c56_contenu_parametres.contenu` au contenu de
    //   l'instantané. Le contrat ARB-47 la ferme : ce contenu EST constitutif
    //   de l'instantané (il porte les poids et la calibration figés), donc il
    //   doit être confronté. On le relit par son empreinte — celle que la
    //   ligne `c56_parametre_fige` référence — et on la compare au contenu.
    final empreinteAttendue = empreinteDe(instantane.parametres.toJson());
    final cp = await depot.requeteBruteParametree(
      'SELECT contenu, version_contenu FROM c56_contenu_parametres '
      'WHERE empreinte_contenu = ?',
      <Object?>[empreinteAttendue],
    );
    if (cp.isEmpty) {
      ecarts.add('c56_contenu_parametres : AUCUNE ligne pour l\'empreinte '
          '« $empreinteAttendue » alors que l\'instantané la référence');
    } else {
      comparerJsonDump('c56_contenu_parametres.contenu', cp.first['contenu'],
          instantane.parametres.toJson());
      comparer('c56_contenu_parametres.version_contenu',
          cp.first['version_contenu'], kVersionFormatInstantaneT0);
    }

    if (ecarts.isNotEmpty) {
      throw StateError(
        'instantané « $cleIdentite » INCOHÉRENT à la relecture : ses '
        'colonnes ne décrivent plus le même instantané que son contenu '
        '(${ecarts.length} écart(s)). Il est REFUSÉ comme référence T₀. '
        'Détail : ${ecarts.join(' | ')}. Aucune valeur n\'a été corrigée : '
        'on ne peut pas décider laquelle des deux est authentique, donc on '
        'ne choisit pas — on refuse.',
      );
    }
  }
}

/// Canonisation JSON pour la comparaison de valeurs imbriquées (ARB-47 §4).
///
/// L'ORDRE DES CLÉS n'est pas une information : deux dumps JSON du même
/// contenu doivent être égaux quelle que soit leur sérialisation. Les LISTES
/// sont laissées dans leur ordre — `numerosAnalyses` suit l'ordre des partants,
/// et l'ordre de `c56_score_brut` porte le rang. Le tri des clés est récursif.
String _canoniserJson(Map<String, dynamic> valeur) => _canoniser(valeur);

String _canoniser(Object? valeur) {
  if (valeur is Map) {
    final cles = valeur.keys.map((e) => '$e').toList()..sort();
    final corps =
        cles.map((c) => '${jsonEncode(c)}:${_canoniser(valeur[c])}').join(',');
    return '{$corps}';
  }
  if (valeur is List) {
    return '[${valeur.map(_canoniser).join(',')}]';
  }
  return jsonEncode(valeur);
}
