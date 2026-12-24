// ═══════════════════════════════════════════════════════════════════════════
//  ARB-57.2 — PERSISTANCE ET RESTAURATION DU JOURNAL DE RÉGULARISATIONS
//
//  CE FICHIER N'EST PAS UN MOTEUR ET NE CALCULE RIEN.
//  Il ne fait que deux choses, et il les fait sans règle métier :
//    ① ÉCRIRE le journal sur le stockage, puis RELIRE pour prouver l'écriture ;
//    ② LIRE le journal au démarrage, et rendre ce qu'il contient.
//
//  POURQUOI LA RELECTURE, ET PAS LE BOOLÉEN DU STOCKAGE
//  ----------------------------------------------------
//  `SharedPreferences.setString` rend `true`/`false`, mais son CACHE mémoire
//  est mis à jour MÊME QUAND LE SUPPORT REFUSE L'ÉCRITURE. Un `true` ne
//  prouve donc rien sur le disque. La règle du dépôt (déjà appliquée par
//  `verifierGainPersiste`) est suivie ici à l'identique : `reload()` d'abord,
//  puis comparaison du contenu réellement relu.
//
//  CE QUE CE DÉPÔT NE PEUT PAS FAIRE
//  ---------------------------------
//  • Il n'ouvre aucune collection de tickets : il ne connaît que SA clé.
//  • Il n'importe aucun service d'apprentissage : une régularisation ne peut
//    donc déclencher ni gradient, ni seuil, ni calibration, ni ELO. La
//    séparation est tenue par ABSENCE D'IMPORT, pas par convention.
//  • Il ne « répare » jamais une entrée illisible : il la compte et la laisse
//    hors du journal. Fabriquer une entrée rendrait l'historique faux.
// ═══════════════════════════════════════════════════════════════════════════

import 'dart:convert';

import 'package:flutter/foundation.dart' show debugPrint, kDebugMode;
import 'package:shared_preferences/shared_preferences.dart';

import 'regularisation_ticket.dart';
import '../services/prefs_coherence.dart';

/// Clé de stockage — stable, versionnée, et propre à ce journal.
///
/// Aucune autre donnée de l'application n'est lue ni écrite sous cette clé.
const String kCleJournalRegularisations = 'regularisations_journal_v1';

/// Résultat d'une lecture de journal, avec la preuve de ce qui a été lu.
class LectureJournalRegularisations {
  final JournalRegularisations journal;

  /// Nombre d'entrées présentes sur le stockage mais ILLISIBLES.
  ///
  /// ⚠️ Rendu à l'appelant pour qu'il puisse le signaler. Une restauration
  ///    partielle silencieuse serait un mensonge par omission : l'utilisateur
  ///    croirait que le journal est complet alors qu'une opération a disparu.
  final int entreesIgnorees;

  /// `true` si la lecture a échoué (stockage illisible, JSON invalide).
  /// Dans ce cas le journal rendu est VIDE, et ce n'est pas « aucun journal » :
  /// c'est « je n'ai pas pu lire ». La distinction est portée par ce drapeau.
  final bool lectureEchouee;

  const LectureJournalRegularisations({
    required this.journal,
    required this.entreesIgnorees,
    required this.lectureEchouee,
  });

  int get nbEntrees => journal.entrees.length;
}

/// CONTRAT du dépôt — c'est lui que le service accepte.
///
/// ⚠️ POURQUOI UN CONTRAT SÉPARÉ, ET CE QUE CELA PERMET DE PROUVER :
///    le service de régularisation doit être testable SANS Flutter, sur un
///    support qui peut TOMBER EN PANNE À UN MOMENT CHOISI. Sans ce contrat, un
///    test ne pourrait pas provoquer une coupure entre « intention écrite » et
///    « ticket écrit » — c'est-à-dire précisément la situation que le §2 exige
///    de rendre inoffensive. Le contrat n'ajoute AUCUN comportement : il ne
///    fait que nommer les deux opérations qui existaient déjà.
abstract class DepotJournalRegularisations {
  /// Lit le journal persisté. Ne modifie rien, ne complète rien.
  Future<LectureJournalRegularisations> lire();

  /// Écrit le journal, puis RELIT pour prouver l'écriture.
  /// Rend `true` UNIQUEMENT si le contenu relu est identique au contenu écrit.
  Future<bool> persister(JournalRegularisations journal);
}

/// Implémentation de PRODUCTION : `SharedPreferences`, avec preuve par
/// relecture.
class DepotJournalRegularisationsPrefs implements DepotJournalRegularisations {
  DepotJournalRegularisationsPrefs._();

  static final DepotJournalRegularisationsPrefs instance =
      DepotJournalRegularisationsPrefs._();

  /// Lit le journal persisté. Ne modifie rien, ne complète rien.
  @override
  Future<LectureJournalRegularisations> lire() async {
    final journal = JournalRegularisations();
    try {
      final prefs = await SharedPreferences.getInstance();
      await PrefsCoherence.instance.reload();
      final brut = prefs.getStringList(kCleJournalRegularisations);
      if (brut == null) {
        // Aucune écriture n'a jamais eu lieu : journal vide, sans échec.
        return LectureJournalRegularisations(
          journal: journal,
          entreesIgnorees: 0,
          lectureEchouee: false,
        );
      }
      final decode = <dynamic>[];
      var ignorees = 0;
      for (final ligne in brut) {
        try {
          decode.add(jsonDecode(ligne));
        } catch (_) {
          ignorees++;
        }
      }
      ignorees += journal.restaurer(decode);
      return LectureJournalRegularisations(
        journal: journal,
        entreesIgnorees: ignorees,
        lectureEchouee: false,
      );
    } catch (e) {
      if (kDebugMode) {
        debugPrint('Journal régularisations : lecture impossible ($e)');
      }
      return LectureJournalRegularisations(
        journal: journal,
        entreesIgnorees: 0,
        lectureEchouee: true,
      );
    }
  }

  /// Écrit le journal, puis RELIT pour prouver l'écriture.
  ///
  /// Rend `true` UNIQUEMENT si le contenu relu est identique, ligne pour ligne,
  /// à ce qui a été demandé. Tout le reste rend `false` : une écriture non
  /// prouvée n'est jamais annoncée comme réussie.
  @override
  Future<bool> persister(JournalRegularisations journal) async {
    final lignes = <String>[
      for (final e in journal.entrees) jsonEncode(e.toJson())
    ];
    try {
      final prefs = await SharedPreferences.getInstance();
      final ecrit = await PrefsCoherence.instance.ecrire(() => prefs.setStringList(kCleJournalRegularisations, lignes));
      if (!ecrit) return false;

      // ⚠️ PREUVE : `reload()` réaligne le cache sur le support réel. Sans lui,
      //    la relecture lirait le CACHE — qui peut porter une valeur que le
      //    disque n'a pas. C'est le défaut déjà mesuré sur les gains.
      await PrefsCoherence.instance.reload();
      final relu = prefs.getStringList(kCleJournalRegularisations);
      if (relu == null || relu.length != lignes.length) return false;
      for (var i = 0; i < lignes.length; i++) {
        if (relu[i] != lignes[i]) return false;
      }
      return true;
    } catch (e) {
      if (kDebugMode) {
        debugPrint('Journal régularisations : écriture impossible ($e)');
      }
      return false;
    }
  }
}
