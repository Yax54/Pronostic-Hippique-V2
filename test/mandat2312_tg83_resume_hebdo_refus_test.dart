// ═══════════════════════════════════════════════════════════════════════════
//  ★ AUDIT 24/12 — TG83 : résumé hebdomadaire du lundi (site n°48)
//
//  RECLASSIFICATION EXIGÉE PAR LA CONSIGNE
//  ───────────────────────────────────────
//  n°48 avait été classé « sans conséquence (au pire un rappel hebdo répété) ».
//  La consigne rappelle qu'une notification hebdomadaire répétée est une
//  ANOMALIE FONCTIONNELLE si elle contrevient au contrat de notification.
//  Le contrat est explicite dans le code : « UNE SEULE bulle par lundi »
//  (garde `if (dernierLundi == todayKey) return;`).
//
//  DÉFAUT MESURÉ
//  ─────────────
//  L'ordre était : émettre la bulle, PUIS écrire le marqueur — et le booléen
//  de `setString` était jeté. Un refus du magasin (false, sans exception)
//  laissait donc le marqueur ABSENT ; `_verifierResumeHebdoLundi()` est appelé
//  à chaque `DataRefreshService.init()` (chaque démarrage) : la bulle était
//  ré-émise le MÊME lundi, autant de fois qu'il y avait de démarrages.
//
//  CORRECTIF (aucun mécanisme nouveau)
//  ───────────────────────────────────
//  Ordre inversé : le marqueur est écrit D'ABORD, la bulle n'est émise QUE si
//  le stockage a confirmé. Un refus n'émet RIEN et reste diagnosticable
//  (`derniereErreurResumeHebdo`). Horloge injectable (même motif que
//  `_horlogeCloture`) + compteur de demandes d'affichage (témoin de mesure).
//
//  ⚠️ AUCUNE donnée métier, aucun poids, aucune formule n'est touché : seul
//     l'anti-doublon d'une notification est écrit.
// ═══════════════════════════════════════════════════════════════════════════
library;

import 'package:flutter_test/flutter_test.dart';

import 'package:pronostic_hippique/services/data_refresh_service.dart';
import 'package:pronostic_hippique/services/ia_memory_service.dart';
import 'package:pronostic_hippique/widgets/ia/ia_bubble_widget.dart';

import 'support/store_refuseur.dart';

const String kCleHebdo = 'data_refresh_resume_hebdo_date';
const String kRapports = 'ia_rapports_v1';

/// Un rapport journalier minimal, daté du lundi visé, pour que
/// `calculerRapportHebdo()` rende un rapport non nul.
/// ⚠️ La clé `ia_rapports_v1` est une **StringList** (`getStringList`).
List<String> _rapports(DateTime lundi) => <String>[
      '{"date":"${lundi.toIso8601String()}",'
          '"nb":3,"nbR":3,"nbP":2,"fg":1,"ft3":2,"ft5":3,'
          '"t3c":0,"t5c":0,"sm":7.5,"disc":[],"mpu":0,"poids":{},'
          '"nbE":0,"note":"Bonne","hre":null,"cdet":[],"ptj":[]}',
    ];

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late StoreRefuseur store;

  // Le LUNDI de la SEMAINE EN COURS, à 9 h.
  //
  // ⚠️ HARNAIS UNIQUEMENT — défaut de fixture daté, MESURÉ comme ANTÉRIEUR à
  //    A48 : la date était figée au 21/12/2026 alors que
  //    `IaMemoryService.calculerRapportHebdo()` borne la semaine avec
  //    `DateTime.now()`. Le lundi 28/12/2026, la semaine a basculé et le
  //    rapport simulé du 21/12 est tombé hors fenêtre : `calculerRapportHebdo()`
  //    rend `null` et AUCUNE assertion TG83 n'est plus atteinte. Reproduit à
  //    l'identique sur le commit de base `8a74e69` (worktree isolé) ⇒ ce n'est
  //    pas une régression de A48.
  //    Aucune assertion n'est touchée : seul le fixture de date est désormais
  //    relatif, comme l'est déjà `calculerRapportHebdo()`.
  final DateTime maintenant = DateTime.now();
  final DateTime lundi =
      DateTime(maintenant.year, maintenant.month, maintenant.day, 9)
          .subtract(Duration(days: maintenant.weekday - 1));

  setUp(() async {
    store = installerStoreRefuseur();
    IaBubbleOverlayState.reinitialiserCompteurAffichagePourTest();
    DataRefreshService.instance
        .injecterHorlogeResumeHebdoPourTest(() => lundi);
  });

  test('TG83-a — marqueur d\'envoi REFUSÉ : AUCUNE bulle n\'est émise et le '
      'refus est diagnosticable (contrat « une bulle par lundi » respecté)',
      () async {
    // Les rapports de la semaine existent → calculerRapportHebdo() rend un
    // rapport, la seule raison de ne rien émettre est donc le refus.
    store.valeurs['flutter.$kRapports'] = _rapports(lundi);
    store.refuser(<String>[kCleHebdo]);

    await IaMemoryService.init();
    await DataRefreshService.instance.verifierResumeHebdoPourTest();

    final int demandes = IaBubbleOverlayState.nbDemandesAffichage;
    final String? erreur = DataRefreshService.instance.derniereErreurResumeHebdo;

    // ignore: avoid_print
    print('[TG83-a] bullesEmises=$demandes | marqueurSurDisque=${store.contient(kCleHebdo)} | '
        'erreur=$erreur');

    // 1. Le marqueur a été refusé : il n'est pas sur le disque.
    expect(store.contient(kCleHebdo), isFalse,
        reason: 'le magasin a refusé : le marqueur n\'existe pas');

    // ★ 2. AUCUNE bulle n'est émise sur un refus : sinon elle serait répétée
    //      à chaque démarrage du même lundi.
    expect(demandes, 0,
        reason: '★ TG83 : un refus d\'écriture du marqueur ne doit produire '
            'AUCUNE émission (sinon ré-émission à chaque init())');

    // ★ 3. Le refus est diagnosticable.
    expect(erreur, isNotNull,
        reason: '★ TG83 : le refus doit rester observable');
  });

  test('TG83-b — marqueur ACCEPTÉ : la bulle est émise UNE SEULE fois, même '
      'si la vérification est rejouée le même lundi', () async {
    store.valeurs['flutter.$kRapports'] = _rapports(lundi);

    await IaMemoryService.init();
    await DataRefreshService.instance.verifierResumeHebdoPourTest();
    final int apres1 = IaBubbleOverlayState.nbDemandesAffichage;

    // Rejeu (chaque démarrage de l'application rappelle cette vérification).
    await DataRefreshService.instance.verifierResumeHebdoPourTest();
    await DataRefreshService.instance.verifierResumeHebdoPourTest();
    final int apres3 = IaBubbleOverlayState.nbDemandesAffichage;

    // ignore: avoid_print
    print('[TG83-b] bullesApres1=$apres1 | bullesApres3=$apres3 | '
        'marqueur=${store.valeurs['flutter.$kCleHebdo']}');

    expect(apres1, 1, reason: 'une émission sur le lundi');
    expect(apres3, 1,
        reason: '★ TG83 : le marqueur confirmé interdit toute ré-émission');
    expect(DataRefreshService.instance.derniereErreurResumeHebdo, isNull);
  });
}
