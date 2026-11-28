/// Résolution et enregistrement de l'identité d'un cheval dans le dépôt.
///
/// ═══════════════════════════════════════════════════════════════════════════
///  POURQUOI CE SERVICE EXISTE
///
///  DÉFAUT MESURÉ (rapport de raccordement, §A.3) : les tables `chevaux`,
///  `chevaux_alias` et `entites_nommees` sont déclarées au schéma, l'interface
///  `DepotConnaissances` sait les écrire (`upsertCheval`, `ajouterAlias`,
///  `upsertEntiteNommee`) — mais **aucun producteur ne les appelle** dans
///  `lib/`. Mesure : `upsertCheval` → 0 appelant, `ajouterAlias` → 0,
///  `upsertEntiteNommee` → 0. Ces tables restaient donc vides, et la
///  résolution d'identité de D-11 n'existait qu'à l'état de code.
///
///  CE QUE CE SERVICE FAIT
///    1. il enregistre l'identité d'un cheval au niveau que les données
///       PERMETTENT réellement (fournisseur > composite > provisoire) ;
///    2. il conserve les GRAPHIES observées comme ALIAS, sans jamais fusionner
///       sur le seul nom normalisé ;
///    3. il enregistre les entités nommées (jockeys/drivers, entraîneurs,
///       hippodromes) avec leur RÔLE, qui les sépare.
///
///  CE QU'IL NE FAIT PAS
///    • aucune fusion automatique entre deux chevaux ;
///    • aucune supposition d'identité : sans preuve, le niveau reste
///      `provisoire` et l'entité est conservée telle quelle ;
///    • aucune réécriture de connaissance existante.
/// ═══════════════════════════════════════════════════════════════════════════
library;

import 'package:flutter/foundation.dart';

import '../_adapters/pont_elo.dart';
import '../_core/depot.dart';
import '../_core/identifiants.dart';

/// Rôles d'entité nommée. Le rôle est une composante de la clé : un même
/// patronyme peut être jockey et entraîneur, ou désigner un hippodrome.
enum RoleEntite {
  jockey('jockey'),
  driver('driver'),
  entraineur('entraineur'),
  hippodrome('hippodrome');

  const RoleEntite(this.code);
  final String code;

  /// Choix du rôle selon la discipline : au trot on parle de driver, au galop
  /// de jockey. C'est une convention de vocabulaire, pas une identité.
  static RoleEntite personneSelonDiscipline(String discipline) {
    final String d = discipline.trim().toUpperCase();
    final bool trot = d.contains('ATTELE') ||
        d.contains('MONTE') ||
        d.contains('TROT');
    return trot ? RoleEntite.driver : RoleEntite.jockey;
  }
}

/// Résultat de l'enregistrement d'une identité.
class ResultatIdentite {
  const ResultatIdentite({
    required this.id,
    required this.niveau,
    required this.enregistre,
    this.motif = '',
  });

  /// Identifiant interne stable, celui qui sert de clé étrangère partout.
  final String id;

  final NiveauIdentite niveau;

  /// `true` si l'écriture a réellement eu lieu (ou était déjà à jour).
  final bool enregistre;

  final String motif;

  @override
  String toString() =>
      'ResultatIdentite($id, ${niveau.name}, enregistre=$enregistre, $motif)';
}

class ResolveurIdentite {
  ResolveurIdentite._();
  static final ResolveurIdentite instance = ResolveurIdentite._();

  DepotConnaissances? get _depot => PontElo.instance.depotPourSauvegarde;

  /// Enregistre l'identité d'un cheval et conserve sa graphie comme alias.
  ///
  /// [idFournisseur] est l'identifiant AUTHENTIQUE publié par le fournisseur
  /// (`'<nom>-<mère>-<père>'` pour le PMU, mesuré sur 471/471 partants). Sa
  /// présence donne le niveau [NiveauIdentite.fournisseur] : c'est le seul
  /// niveau qui permet de distinguer deux homonymes.
  ///
  /// ⚠️ SANS identifiant fournisseur ET sans année de naissance fiable, le
  ///    niveau reste [NiveauIdentite.provisoire] : on enregistre, on ne
  ///    prétend rien, et on ne fusionne pas.
  Future<ResultatIdentite> enregistrerCheval({
    required String nom,
    String idFournisseur = '',
    int? anneeNaissance,
    String? sexe,
    String? disciplineObservee,
  }) async {
    final DepotConnaissances? d = _depot;
    final String nomBrut = nom.trim();

    if (nomBrut.isEmpty) {
      return const ResultatIdentite(
        id: '',
        niveau: NiveauIdentite.provisoire,
        enregistre: false,
        motif: 'nom_vide',
      );
    }

    // ── Choix du niveau, par le mécanisme VALIDÉ ─────────────────────────
    final IdentiteCheval identite = idFournisseur.trim().isNotEmpty
        ? identiteFournisseur(
            idFournisseur: idFournisseur,
            nom: nomBrut,
            anneeNaissance: anneeNaissance,
            sexe: sexe,
            disciplineObservee: disciplineObservee,
          )
        : identiteComposite(
            nom: nomBrut,
            anneeNaissance: anneeNaissance,
            sexe: sexe,
            disciplineObservee: disciplineObservee,
          );

    if (d == null) {
      return ResultatIdentite(
        id: identite.id,
        niveau: identite.niveau,
        enregistre: false,
        motif: 'depot_indisponible',
      );
    }

    try {
      await d.upsertCheval(identite, nomAffichage: nomBrut);

      // ── Alias : la GRAPHIE observée est conservée, jamais fusionnée ────
      //
      //   On ajoute l'alias seulement s'il diffère du nom normalisé, pour ne
      //   pas dupliquer la ligne principale. `ajouterAlias` est idempotent
      //   (clé primaire composite), un rejeu n'ajoute donc rien.
      final String nomNormalise = normaliserNom(nomBrut);
      if (normaliserNom(nomBrut) != nomBrut.trim().toUpperCase()) {
        await d.ajouterAlias(identite.id, nomNormalise, 'graphie_observee');
      }
      if (idFournisseur.trim().isNotEmpty) {
        // L'identifiant fournisseur est aussi conservé comme alias : il permet
        // de retrouver l'entité depuis un import futur sans recalcul.
        await d.ajouterAlias(
          identite.id,
          normaliserNom(idFournisseur),
          'identifiant_fournisseur',
        );
      }

      return ResultatIdentite(
        id: identite.id,
        niveau: identite.niveau,
        enregistre: true,
        motif: 'ecrit',
      );
    } catch (e) {
      if (kDebugMode) debugPrint('[ResolveurIdentite] cheval : $e');
      return ResultatIdentite(
        id: identite.id,
        niveau: identite.niveau,
        enregistre: false,
        motif: 'erreur',
      );
    }
  }

  /// Enregistre une entité nommée (personne ou hippodrome) avec son rôle.
  ///
  /// Rend l'identifiant interne, ou la chaîne vide si le nom est vide ou si le
  /// dépôt n'est pas disponible. Le rôle sépare jockey/driver/entraîneur/
  /// hippodrome : deux entités de même nom et de rôles différents ne sont
  /// JAMAIS confondues.
  Future<String> enregistrerEntite({
    required RoleEntite role,
    required String nom,
  }) async {
    final DepotConnaissances? d = _depot;
    final String n = nom.trim();
    if (d == null || n.isEmpty) return '';
    try {
      return await d.upsertEntiteNommee(role: role.code, nom: n);
    } catch (e) {
      if (kDebugMode) debugPrint('[ResolveurIdentite] entité : $e');
      return '';
    }
  }

  /// Enregistre en une passe les entités nommées d'un partant.
  ///
  /// Ne fait rien pour les champs vides : une absence reste une absence.
  Future<void> enregistrerEntitesDuPartant({
    required String discipline,
    String personne = '',
    String entraineur = '',
    String hippodrome = '',
  }) async {
    if (personne.trim().isNotEmpty) {
      await enregistrerEntite(
        role: RoleEntite.personneSelonDiscipline(discipline),
        nom: personne,
      );
    }
    if (entraineur.trim().isNotEmpty) {
      await enregistrerEntite(role: RoleEntite.entraineur, nom: entraineur);
    }
    if (hippodrome.trim().isNotEmpty) {
      await enregistrerEntite(role: RoleEntite.hippodrome, nom: hippodrome);
    }
  }

  /// Compte les entités enregistrées, pour vérifier qu'un producteur a bien
  /// alimenté la table. Sert aux mesures, pas au calcul métier.
  Future<int> compterEntites() async {
    final DepotConnaissances? d = _depot;
    if (d == null) return 0;
    try {
      return await d.compterEntites();
    } catch (_) {
      return 0;
    }
  }
}
