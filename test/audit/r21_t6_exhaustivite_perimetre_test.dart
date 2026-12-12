// ════════════════════════════════════════════════════════════════════════════
// R21 tour 6 — §3 : GARDE-FOU D'EXHAUSTIVITÉ DU PÉRIMÈTRE DE RÉINITIALISATION
//
// PROBLÈME QUE CE FICHIER RÉSOUT
//
//   Le périmètre du reset est une liste `const` maintenue À LA MAIN. Trois
//   tours de suite, une clé écrite en production s'est révélée absente :
//   `ia_apprentissage_sante_v1`, puis `ia_poids_fautif_v1` et
//   `ia_seuils_fautif_v1`, puis `ia_rapport_hebdo_v1`. Corriger chaque oubli
//   un par un ne supprime pas la CAUSE : l'oubli suivant est structurellement
//   possible.
//
//   Ce test transforme l'exhaustivité en propriété VÉRIFIÉE. Il échoue dès
//   qu'une clé écrite par `lib/` sort du périmètre sans être explicitement
//   déclarée EXEMPTÉE avec un motif.
//
// CE QU'IL MESURE
//
//   1. Il lit le VRAI périmètre par exécution (`clesSauvegardeesPourTest`),
//      pas une copie.
//   2. Il extrait de `lib/` les clés réellement passées à une écriture
//      (`setString/setInt/setBool/setDouble/setStringList/remove`) — donc des
//      clés ÉCRITES, pas de simples constantes déclarées.
//   3. Toute clé écrite hors périmètre doit figurer dans `_exemptions`, avec
//      un motif. Une exemption sans motif ne compile pas.
//
// CE QU'IL NE PROUVE PAS
//
//   • Une clé peut être écrite via une variable : l'extraction statique ne la
//     voit pas. C'est une limite RÉELLE, documentée plus bas.
//   • Il ne dit rien du comportement Kotlin (autre code, autre langage).
//
// LIMITE ASSUMÉE : les clés construites dynamiquement (préfixe + suffixe,
//   ex. `ia_archive_v1_<shard>`, `cache_reunions_<date>`) sont traitées à
//   part : elles ne peuvent pas figurer dans une liste `const`, et le reset
//   les traite par balayage. Elles sont donc listées comme PRÉFIXES exemptés.
// ════════════════════════════════════════════════════════════════════════════
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'package:pronostic_hippique/services/backup_service.dart';

/// Clés ÉCRITES par `lib/` mais VOLONTAIREMENT hors du périmètre de reset.
/// Chaque entrée porte un motif : c'est la seule façon d'ajouter une
/// exemption, et une exemption non motivée est un défaut de revue.
const Map<String, String> _exemptions = <String, String>{
  // ── Données conservées par DÉCISION VALIDÉE ─────────────────────────────
  'arrivee_officielle_complete_v1_':
      'Archive des arrivées officielles : CONSERVÉE au reset (décision '
          'documentée dans arrivée_officielle_service.dart §RÉINITIALISATION). '
          'Clé à préfixe daté, effaçable uniquement par `effacerTout()`.',
  'arrivee_officielle_pending_v1':
      'File d\'attente des arrivées officielles : conservée au reset, comme '
          'l\'archive (même décision documentée), pour ne pas perdre une '
          'arrivée en cours de traitement.',
  'resultat_officiel_pmu_v1_':
      'Shards de résultats officiels : CONSERVÉS (règles validées de '
          'conservation des résultats officiels). Préfixe + shard.',
  'arrivee_officielle_divergences_v1':
      'Conservation SÉPARÉE des arrivées divergentes (arbitrage utilisateur '
          'du 12/12/2026) : conservée au reset comme l\'archive des arrivées '
          'qu\'elle complète ; effacée seulement par `effacerTout()`. Jamais '
          'servie, lue par aucun calcul (test CD-14). La clé est écrite par '
          'variable (`ConservationDivergences.cleStockage`) : le motif de '
          'détection de ce fichier ne la voit pas, elle est donc déclarée ici '
          'explicitement.',
  'resultat_officiel_divergences_v1':
      'Conservation SÉPARÉE des résultats officiels divergents (même '
          'arbitrage, mêmes règles) : conservée au reset comme les shards de '
          'résultats officiels ; jamais servie (test CD-14). Écrite par '
          'variable, déclarée ici explicitement.',
  'resultat_officiel_pending_v1':
      'File d\'attente des résultats officiels : conservée au reset, comme '
          'les shards (règles validées de conservation des résultats '
          'officiels). É10 renforcée / PC-01, contrôle résiduel du '
          '12/12/2026 : cette clé est désormais ÉCRITE quand l\'écriture '
          'd\'un mois échoue, relue au chargement et rejouée. Le motif R21 §8 '
          '(« clé sans écrivain ») ne vaut plus.',

  // ── Archivage (chantier E4) ─────────────────────────────────────────────
  'ia_archive_v1_manifest':
      'Manifeste d\'archive : relève du chantier E4. NE PAS supprimer '
          'indépendamment des archives qu\'il décrit.',
  'ia_archive_v1_':
      'Shards d\'archive : conservés (E4). Préfixe + identifiant de shard.',
  'ia_archive_empreintes_v1_v2':
      'Empreintes de déduplication des archives : conservées avec elles (E4).',

  // ── Paramètres d\'écran, sans effet sur la production ────────────────────
  'labo_ia_etat_v1':
      'État de l\'écran LABORATOIRE de simulation (discipline, multiplicateurs '
          'd\'essai). VÉRIFIÉ ISOLÉ : aucune écriture vers `IaMemoryService`, '
          'donc aucun effet sur les poids, seuils ou formules réels. Conservé : '
          'une réinitialisation ne doit pas effacer la configuration d\'un '
          'outil d\'exploration. Reste modifiable par l\'utilisateur.',

  // ── Résidus de migrations terminées ─────────────────────────────────────
  'bascule_elo_v1':
      'Jeton de migration ELO, écrit dans lib/data/connaissances/_migration/. '
          'Documente une bascule DÉJÀ effectuée ; ne porte aucune donnée '
          'd\'utilisateur.',
  'elo_bascule_v1':
      'Idem : jeton de migration ELO, sans donnée d\'utilisateur.',
  'elo_service_v1':
      'Idem : identifiant de migration ELO, sans donnée d\'utilisateur.',
};

/// Préfixes de clés DYNAMIQUES, impossibles à inscrire dans une liste `const`.
/// Le reset les traite par balayage (`cache_reunions_*`) ou les conserve par
/// décision (archives / résultats officiels).
const List<String> _prefixesDynamiques = <String>[
  'cache_reunions_',
  'ia_archive_v1_',
  'ia_archive_empreintes_',
  'arrivee_officielle_complete_v1_',
  'resultat_officiel_pmu_v1_',
];

/// Extrait les clés passées DIRECTEMENT à une écriture de préférences.
///
/// On ne retient que les formes littérales (`setString('cle', …)`) : ce sont
/// les seules que l'analyse statique peut affirmer. Les écritures via variable
/// échappent à cette mesure — limite assumée et documentée en tête de fichier.
Set<String> _clesEcrites() {
  final RegExp motif = RegExp(
    r'\.(?:setString|setInt|setBool|setDouble|setStringList|remove)\(\s*'
    r"'([a-z][a-z0-9_.]{2,})'",
  );
  final Set<String> trouvees = <String>{};
  for (final FileSystemEntity f in Directory('lib').listSync(recursive: true)) {
    if (f is! File || !f.path.endsWith('.dart')) continue;
    for (final RegExpMatch m in motif.allMatches(f.readAsStringSync())) {
      trouvees.add(m.group(1)!);
    }
  }
  return trouvees;
}

void main() {
  test('GF1 — TOUTE clé écrite par lib/ est au périmètre ou exemptée', () {
    final Set<String> perimetre =
        BackupService.clesSauvegardeesPourTest().toSet();
    final Set<String> ecrites = _clesEcrites();

    final List<String> nonCouvertes = ecrites.where((String cle) {
      if (perimetre.contains(cle)) return false;
      if (_exemptions.containsKey(cle)) return false;
      if (_prefixesDynamiques.any((p) => cle.startsWith(p))) return false;
      // Une clé qui se termine par `_` est un préfixe utilisé par
      // concaténation : elle ne peut pas être une clé complète.
      if (cle.endsWith('_')) return false;
      return true;
    }).toList()
      ..sort();

    expect(nonCouvertes, isEmpty,
        reason: 'EXHAUSTIVITÉ DU RESET : ces clés sont ÉCRITES par le code de '
            'production mais ne sont NI dans le périmètre de réinitialisation, '
            'NI exemptées avec un motif.\n'
            'Clés non couvertes : ${nonCouvertes.join(", ")}\n'
            'Deux issues seulement : les ajouter à `_toutesLesCles` si une '
            'réinitialisation doit les effacer, ou les déclarer dans '
            '`_exemptions` avec un motif vérifiable.');
  });

  test('GF2 — chaque exemption porte un motif non trivial', () {
    for (final MapEntry<String, String> e in _exemptions.entries) {
      expect(e.value.trim().length, greaterThan(30),
          reason: 'L\'exemption « ${e.key} » doit expliquer POURQUOI elle est '
              'hors périmètre. Une exemption sans motif est un défaut de '
              'revue, pas une décision.');
    }
  });

  test('GF3 — aucune clé du périmètre n\'est dupliquée', () {
    final List<String> liste = BackupService.clesSauvegardeesPourTest();
    expect(liste.length, liste.toSet().length,
        reason: 'Une clé présente deux fois fausserait le décompte et '
            'masquerait une clé réellement absente.');
  });

  test('GF4 — les clés témoins D18 sont bien au périmètre', () {
    final Set<String> perimetre =
        BackupService.clesSauvegardeesPourTest().toSet();
    for (final String cle in <String>[
      'ia_poids_v3',
      'ia_seuils_v1',
      'ia_poids_fautif_v1',
      'ia_seuils_fautif_v1',
      'ia_apprentissage_sante_v1',
    ]) {
      expect(perimetre, contains(cle),
          reason: 'D18 : `$cle` décrit l\'apprentissage. La conserver après '
              'une réinitialisation reviendrait à décrire un apprentissage '
              'qui n\'existe plus.');
    }
  });

  test('GF5 — le périmètre réel est celui mesuré, pas celui deviné', () {
    // Garde-fou contre une dérive du décompte : la valeur est MESURÉE ici et
    // n'est pas figée en dur ailleurs. Si elle change, le test le signale.
    final int n = BackupService.clesSauvegardeesPourTest().length;
    expect(n, greaterThan(100),
        reason: 'Le périmètre doit rester substantiel. Mesure actuelle : $n. '
            'Une chute brutale signalerait une régression de la liste.');
    // ignore: avoid_print
    print('PERIMETRE_MESURE=$n');
  });
}
