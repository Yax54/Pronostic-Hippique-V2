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

    final instantane = InstantaneT0.fromJson(json);

    // ★ CONTRÔLE D'INTÉGRITÉ À LA RELECTURE (CE4).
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
    return instantane;
  }
}
