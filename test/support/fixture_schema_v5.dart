// ═══════════════════════════════════════════════════════════════════════
//  FIXTURE v5 — BASE v5 VÉRITABLE, CONSTRUITE SANS LE SCHÉMA COURANT
//
//  ⚠️ CE FICHIER NE DOIT JAMAIS IMPORTER `schema_sqlite.dart`.
//     Il importe `schema_v5_c56.dart` — le DDL HISTORIQUE de la v5 — et la
//     fixture v4. C'est la condition de non-circularité de la preuve
//     « neuve v6 ≡ migrée v6 » : si la base v5 de départ était produite par
//     `kInstructionsCreationV6` ou par `_appliquerSchema`, la migration
//     comparerait la v6 à elle-même.
//
//  ⚠️ POURQUOI `schema_v5_c56.dart` EST IMPORTÉ DEPUIS UN TEST, ALORS QUE LE
//     TEST DE CONFORMITÉ v5 RECOPIE SA LISTE DE TABLES.
//     Les deux gestes ne mesurent pas la même chose :
//       · `e4_d_conformite_schema_v5_test.dart` recopie les NOMS de tables pour
//         vérifier que la production les crée — une liste recopiée y est une
//         assertion indépendante ;
//       · ici, on veut CONSTRUIRE une base v5 réelle. Utiliser le DDL de
//         production est alors la seule source correcte : une main recopiée
//         pourrait diverger, et la migration serait testée contre une v5 qui
//         n'a jamais existé.
// ═══════════════════════════════════════════════════════════════════════

import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:pronostic_hippique/data/connaissances/_adapters/schema_v5_c56.dart'
    show kInstructionsCreationV5;

import 'fixture_schema_v4.dart' show kInstructionsCreationV4;

/// Crée une base au schéma v5 RÉEL : les 18 tables v4 puis les 8 tables v5.
///
/// `PRAGMA user_version` est posé à 5 par `openDatabase(version: 5)`, ce qui
/// est exactement ce que produisait la production avant ARB-46.
Future<Database> creerBaseV5(String chemin) async {
  final db = await databaseFactoryFfi.openDatabase(
    chemin,
    options: OpenDatabaseOptions(
      version: 5,
      onCreate: (d, _) async {
        for (final instruction in kInstructionsCreationV4) {
          await d.execute(instruction);
        }
        for (final instruction in kInstructionsCreationV5) {
          await d.execute(instruction);
        }
      },
    ),
  );
  return db;
}

/// Peuple une base v5 avec des données REPRÉSENTATIVES des huit tables.
///
/// ⚠️ Les valeurs sont choisies pour rendre une erreur de recopie VISIBLE :
///    chaque texte est distinct et reconnaissable, chaque nombre est non rond,
///    et les relations sont réelles (un pronostic, ses paramètres, ses scores,
///    son verrou, ses références). Une recopie qui décalerait une colonne
///    d'un rang produirait une incohérence détectable, pas un silence.
///
/// Rend la carte des valeurs attendues, indexée par table puis par id, afin
/// que les assertions comparent contre des ATTENDUS EXPLICITES et non contre
/// les lignes relues après migration (ce qui serait tautologique).
Future<Map<String, Map<String, Map<String, Object?>>>> peuplerV5(
  Database db, {
  String? cleIdentiteForcee,
  String? contenuSansVersion,
  String? versionInconnue,
}) async {
  final horodatage = '2026-11-22T10:15:30.000Z';

  // Le contenu sérialisé porte RÉELLEMENT son champ de version : c'est ce
  // qu'ARB-22 exige de lire, et c'est ce qui rend la migration possible sans
  // inventer de valeur.
  final contenuInstantane =
      contenuSansVersion ??
      '{"format":"${versionInconnue ?? 't0-v1'}","id":"pi_001","bruts":[]}';

  final contenuParametres =
      '{"format":"${versionInconnue ?? 't0-v1'}","poids":19}';
  final contenuActualisation =
      '{"format":"${versionInconnue ?? 't0-v1'}","rang":2}';

  await db.insert('c56_contenu_parametres', <String, Object?>{
    'empreinte_contenu': 'cp_001',
    'contenu': contenuParametres,
    'cree_le': horodatage,
  });

  await db.insert('c56_pronostic_initial', <String, Object?>{
    'id': 'pi_001',
    'cle_course': 'co_0123456789abcdef',
    'cle_identite': cleIdentiteForcee ?? 'ci_0123456789abcdef',
    'empreinte': 'e' * 64,
    'instant_t0': '2026-11-22T10:00:00.000Z',
    'heure_depart': '2026-11-22T14:45:00.000Z',
    'discipline': 'Trot Attelé',
    'discipline_normalisee': 'trot_attele',
    'nombre_partants': 14,
    'numeros_analyses': '[1,2,3,4,5,6,7,8,9,10,11,12,13,14]',
    'arrivee_groupes': null,
    'arrivee_definitive': 0,
    'statut_course': 'programmee',
    'version_moteur': 'ia-pronostic-v9.93',
    'version_schema': 5,
    'contenu': contenuInstantane,
    'cree_le': horodatage,
  });

  await db.insert('c56_parametre_fige', <String, Object?>{
    'id': 'pf_001',
    'id_pronostic_initial': 'pi_001',
    'empreinte_contenu': 'cp_001',
    'poids_effectifs': '{"f":0.07,"g":0.06}',
    'poids_complets': '{"f":0.07,"g":0.06,"r":0.05}',
    'calibration': 0.9375,
    'min_s': 41.25,
    'max_s': 88.75,
    'range_s': 47.5,
    'ratio_norme': 0.75,
    'normalisation_effectuee': 1,
    'motif_sortie': null,
    'cree_le': horodatage,
  });

  for (var n = 1; n <= 3; n++) {
    await db.insert('c56_score_brut', <String, Object?>{
      'id': 'sb_00$n',
      'id_pronostic_initial': 'pi_001',
      'numero': '$n',
      'score_brut': 50.0 + n * 3.125,
      'cree_le': horodatage,
    });
    await db.insert('c56_score_normalise', <String, Object?>{
      'id': 'sn_00$n',
      'id_pronostic_initial': 'pi_001',
      'numero': '$n',
      'score_normalise': 60.0 + n * 2.5,
      'rang_initial': n,
      'cree_le': horodatage,
    });
  }

  await db.insert('c56_actualisation', <String, Object?>{
    'id': 'act_001',
    'id_pronostic_initial': 'pi_001',
    'instant_actualisation': '2026-11-22T13:00:00.000Z',
    'nombre_partants_actualise': 13,
    'numeros_actualises': '[1,2,3,4,5,6,7,8,9,10,11,12,13]',
    'champ_evolue': 1,
    'contenu': contenuActualisation,
    'cree_le': horodatage,
  });

  await db.insert('c56_reference_externe', <String, Object?>{
    'id': 'ref_001',
    'id_pronostic_initial': 'pi_001',
    'auteur': 'PMU',
    'classement': '[7,3,11,5]',
    'acquis_le': '2026-11-22T09:30:00.000Z',
    'heure_depart': '2026-11-22T14:45:00.000Z',
    'preuve_temporelle': 'declaration_pmu',
    'disponible_avant_t10': 1,
    'marge_minutes': 315,
    'libelle_source': 'pronostic_pmu',
    'retenu': 1,
    'motif_ecart': null,
    'empreinte_origine': 'f' * 64,
    'cree_le': horodatage,
  });

  await db.insert('c56_verrou', <String, Object?>{
    'id': 'ver_001',
    'id_pronostic_initial': 'pi_001',
    'cible_t10': '2026-11-22T14:35:00.000Z',
    'instant_verrouillage': '2026-11-22T13:20:00.000Z',
    'etat': 'pose',
    'cree_le': horodatage,
  });

  // Une seconde course, pour que l'unicité de `cle_identite` soit mesurée sur
  // plus d'une ligne (une table à une seule ligne ne prouve pas une unicité).
  await db.insert('c56_pronostic_initial', <String, Object?>{
    'id': 'pi_002',
    'cle_course': 'co_fedcba9876543210',
    'cle_identite': 'ci_fedcba9876543210',
    'empreinte': 'a' * 64,
    'instant_t0': '2026-11-22T10:05:00.000Z',
    'heure_depart': '2026-11-22T15:15:00.000Z',
    'discipline': 'Plat',
    'discipline_normalisee': 'plat',
    'nombre_partants': 9,
    'numeros_analyses': '[1,2,3,4,5,6,7,8,9]',
    'arrivee_groupes': null,
    'arrivee_definitive': 0,
    'statut_course': 'programmee',
    'version_moteur': 'ia-pronostic-v9.93',
    'version_schema': 5,
    'contenu': contenuInstantane,
    'cree_le': horodatage,
  });

  return <String, Map<String, Map<String, Object?>>>{
    'c56_contenu_parametres': <String, Map<String, Object?>>{
      'cp_001': <String, Object?>{
        'empreinte_contenu': 'cp_001',
        'contenu': contenuParametres,
        'cree_le': horodatage,
      },
    },
    'c56_pronostic_initial': <String, Map<String, Object?>>{
      'pi_001': <String, Object?>{
        'id': 'pi_001',
        'cle_course': 'co_0123456789abcdef',
        'cle_identite': cleIdentiteForcee ?? 'ci_0123456789abcdef',
        'empreinte': 'e' * 64,
        'instant_t0': '2026-11-22T10:00:00.000Z',
        'heure_depart': '2026-11-22T14:45:00.000Z',
        'discipline': 'Trot Attelé',
        'discipline_normalisee': 'trot_attele',
        'nombre_partants': 14,
        'numeros_analyses': '[1,2,3,4,5,6,7,8,9,10,11,12,13,14]',
        'arrivee_groupes': null,
        'arrivee_definitive': 0,
        'statut_course': 'programmee',
        'version_moteur': 'ia-pronostic-v9.93',
        'version_schema': 5,
        'contenu': contenuInstantane,
        'cree_le': horodatage,
      },
      'pi_002': <String, Object?>{
        'id': 'pi_002',
        'cle_course': 'co_fedcba9876543210',
        'cle_identite': 'ci_fedcba9876543210',
        'empreinte': 'a' * 64,
        'instant_t0': '2026-11-22T10:05:00.000Z',
        'heure_depart': '2026-11-22T15:15:00.000Z',
        'discipline': 'Plat',
        'discipline_normalisee': 'plat',
        'nombre_partants': 9,
        'numeros_analyses': '[1,2,3,4,5,6,7,8,9]',
        'arrivee_groupes': null,
        'arrivee_definitive': 0,
        'statut_course': 'programmee',
        'version_moteur': 'ia-pronostic-v9.93',
        'version_schema': 5,
        'contenu': contenuInstantane,
        'cree_le': horodatage,
      },
    },
    'c56_parametre_fige': <String, Map<String, Object?>>{
      'pf_001': <String, Object?>{
        'id': 'pf_001',
        'id_pronostic_initial': 'pi_001',
        'empreinte_contenu': 'cp_001',
        'poids_effectifs': '{"f":0.07,"g":0.06}',
        'poids_complets': '{"f":0.07,"g":0.06,"r":0.05}',
        'calibration': 0.9375,
        'min_s': 41.25,
        'max_s': 88.75,
        'range_s': 47.5,
        'ratio_norme': 0.75,
        'normalisation_effectuee': 1,
        'motif_sortie': null,
        'cree_le': horodatage,
      },
    },
    'c56_verrou': <String, Map<String, Object?>>{
      'ver_001': <String, Object?>{
        'id': 'ver_001',
        'id_pronostic_initial': 'pi_001',
        'cible_t10': '2026-11-22T14:35:00.000Z',
        'instant_verrouillage': '2026-11-22T13:20:00.000Z',
        'etat': 'pose',
        'cree_le': horodatage,
      },
    },
    'c56_reference_externe': <String, Map<String, Object?>>{
      'ref_001': <String, Object?>{
        'id': 'ref_001',
        'id_pronostic_initial': 'pi_001',
        'auteur': 'PMU',
        'classement': '[7,3,11,5]',
        'acquis_le': '2026-11-22T09:30:00.000Z',
        'heure_depart': '2026-11-22T14:45:00.000Z',
        'preuve_temporelle': 'declaration_pmu',
        'disponible_avant_t10': 1,
        'marge_minutes': 315,
        'libelle_source': 'pronostic_pmu',
        'retenu': 1,
        'motif_ecart': null,
        'empreinte_origine': 'f' * 64,
        'cree_le': horodatage,
      },
    },
    'c56_actualisation': <String, Map<String, Object?>>{
      'act_001': <String, Object?>{
        'id': 'act_001',
        'id_pronostic_initial': 'pi_001',
        'instant_actualisation': '2026-11-22T13:00:00.000Z',
        'nombre_partants_actualise': 13,
        'numeros_actualises': '[1,2,3,4,5,6,7,8,9,10,11,12,13]',
        'champ_evolue': 1,
        'contenu': contenuActualisation,
        'cree_le': horodatage,
      },
    },
  };
}

/// Peuple les 18 tables historiques avec des valeurs reconnaissables.
///
/// ⚠️ Ces données servent de TÉMOIN : si la migration v6 touchait une table
///    historique, la comparaison avant/après le montrerait.
Future<void> peuplerHistoriqueV4(Database db) async {
  const t = '2026-11-01T08:00:00.000Z';
  await db.insert('chevaux', <String, Object?>{
    'id': 'ch_001',
    'nom_normalise': 'ideal du moulin',
    'nom_affichage': 'IDEAL DU MOULIN',
    'niveau_identite': 'valide',
    'id_fournisseur': 'pmu_1234',
    'annee_naissance': 2018,
    'sexe': 'H',
    'cree_le': t,
    'maj_le': t,
  });
  await db.insert('elo_ratings', <String, Object?>{
    'id': 'ELO:ideal_du_moulin:trot',
    'nom_origine': 'IDEAL DU MOULIN',
    'nom_normalise': 'ideal_du_moulin',
    'discipline': 'trot',
    'rating': 1448.322864781434,
    'nb': 42,
    'var': -51.677135218565944,
    'id_cheval': 'ch_001',
    'cree_le': t,
    'maj_le': t,
  });
}
