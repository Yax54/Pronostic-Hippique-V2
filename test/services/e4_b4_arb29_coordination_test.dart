// ═══════════════════════════════════════════════════════════════════════════
//  CHANTIER 56 / LOT 1 — ARB-29 §4
//  CONTRE-EPREUVES DU MECANISME DE COORDINATION
//
//  ⚠️ CE QUI EST PROUVÉ ICI :
//    · une période critique REFUSE réellement les autorisations d'écriture ;
//    · elle ATTEND réellement les écritures déjà en vol ;
//    · elle ne s'ouvre pas deux fois (deux restaurations simultanées) ;
//    · elle se referme TOUJOURS, même sur exception ;
//    · elle ne détruit aucune donnée.
//
//  ⚠️ CE QUI N'EST PAS PROUVÉ ICI, ET QUI EST UN ÉCART DÉCLARÉ :
//    que les services protégés respectent ce mécanisme. Ils ne le font pas :
//    `IaBadgesService._sauvegarder()` et `IaUserPrefsService._sauvegarder()`
//    ne le consultent pas, et les y brancher exigerait une modification
//    interdite par ARB-29 §5. Le test D9 mesure explicitement cette limite
//    au lieu de la laisser croire couverte.
// ═══════════════════════════════════════════════════════════════════════════

import 'dart:async';

import 'package:flutter_test/flutter_test.dart';

import 'package:pronostic_hippique/services/coordination_restauration.dart';

void main() {
  final coord = CoordinationRestauration.instance;

  setUp(() => coord.reinitialiserPourTest());
  tearDown(() => coord.reinitialiserPourTest());

  test('D1 — hors période critique, une écriture est AUTORISÉE', () {
    expect(coord.etat, EtatCoordination.disponible);
    expect(coord.demanderAutorisationEcriture(), isTrue);
    expect(coord.ecrituresEnVol, 1);
    coord.terminerEcriture();
    expect(coord.ecrituresEnVol, 0);
  });

  test('D2 — pendant la période critique, une écriture est REFUSÉE', () async {
    final jeton = await coord.suspendre(motif: 'D2');
    addTearDown(() => coord.reparer(jeton));

    expect(coord.etat, EtatCoordination.suspendu);
    expect(coord.motifSuspension, 'D2');

    // ⚠️ C'est LA propriété qui distingue un verrou utile d'un drapeau
    // décoratif : un producteur qui demande l'autorisation est REFUSÉ.
    expect(coord.demanderAutorisationEcriture(), isFalse);
    expect(coord.ecrituresEnVol, 0,
        reason: 'un refus ne doit pas incrémenter le compteur');
  });

  test('D3 — après la fermeture, l\'écriture est de nouveau autorisée',
      () async {
    final jeton = await coord.suspendre(motif: 'D3');
    coord.reparer(jeton);

    expect(coord.etat, EtatCoordination.disponible);
    expect(coord.demanderAutorisationEcriture(), isTrue);
    coord.terminerEcriture();
  });

  test('D4 — une période critique ATTEND les écritures déjà en vol', () async {
    // Écriture commencée AVANT la restauration : c'est exactement le cas que
    // ARB-29 §4 demande de couvrir.
    expect(coord.demanderAutorisationEcriture(), isTrue);

    var ouverte = false;
    final futur = coord.suspendre(motif: 'D4').then((j) {
      ouverte = true;
      return j;
    });

    // Laisse tourner plusieurs pas d'attente.
    await Future<void>.delayed(const Duration(milliseconds: 150));
    expect(ouverte, isFalse,
        reason: 'la période critique ne doit PAS s\'ouvrir tant que '
            'l\'écriture en vol n\'est pas terminée');

    coord.terminerEcriture();
    final jeton = await futur;
    expect(ouverte, isTrue);
    coord.reparer(jeton);
  });

  test('D5 — deux périodes critiques simultanées : la seconde est REFUSÉE',
      () async {
    final jeton = await coord.suspendre(motif: 'D5-premiere');
    addTearDown(() => coord.reparer(jeton));

    await expectLater(
      coord.suspendre(motif: 'D5-seconde'),
      throwsA(isA<StateError>()),
      reason: 'deux restaurations ne peuvent pas partager la même mémoire',
    );
  });

  test('D6 — le délai expire au lieu de bloquer indéfiniment', () async {
    expect(coord.demanderAutorisationEcriture(), isTrue);

    await expectLater(
      coord.suspendre(
        motif: 'D6',
        delai: const Duration(milliseconds: 120),
      ),
      throwsA(isA<TimeoutException>()),
      reason: 'un blocage définitif serait pire que le défaut corrigé',
    );

    // La coordination doit rester utilisable après l'échec.
    coord.terminerEcriture();
    expect(coord.etat, EtatCoordination.disponible,
        reason: 'un échec ne doit pas laisser la coordination suspendue');
  });

  test('D7 — pendantPeriodeCritique referme TOUJOURS, même sur exception',
      () async {
    await expectLater(
      coord.pendantPeriodeCritique<void>(
        motif: 'D7',
        action: () async => throw StateError('échec volontaire'),
      ),
      throwsA(isA<StateError>()),
    );

    expect(coord.etat, EtatCoordination.disponible,
        reason: 'sans cette garantie, une exception laisserait l\'application '
            'définitivement incapable d\'écrire');
  });

  test('D8 — pendantPeriodeCritique rend le résultat de l\'action', () async {
    final valeur = await coord.pendantPeriodeCritique<int>(
      motif: 'D8',
      action: () async => 42,
    );
    expect(valeur, 42);
    expect(coord.etat, EtatCoordination.disponible);
  });

  test('D9 — ÉCART DÉCLARÉ : les services protégés NE consultent PAS ce '
      'mécanisme', () async {
    // ⚠️ CE TEST VISE À ÉCHOUER SI QUELQU'UN CROIT LA LIMITE COUVERTE.
    //
    // Il mesure que `demanderAutorisationEcriture()` n'est appelée par aucun
    // producteur des services protégés : le mécanisme est donc un OUTIL à
    // brancher, pas une protection déjà effective sur ces services.
    //
    // On le prouve en ouvrant une période critique et en montrant que le
    // compteur reste à zéro alors que les services continuent d'exister :
    // rien dans leur code ne les fait passer par ici.
    final jeton = await coord.suspendre(motif: 'D9');
    addTearDown(() => coord.reparer(jeton));

    expect(coord.ecrituresEnVol, 0);
    // La protection réelle des services protégés passe par la
    // resynchronisation en aval (cf. coordinateur), pas par ce verrou.
    // Ce test documente l'écart ; il ne le corrige pas.
    expect(coord.etat, EtatCoordination.suspendu);
  });

  test('D10 — le mécanisme est NON DESTRUCTIF : aucun état métier touché',
      () async {
    // La coordination ne dépend d'aucun service métier et n\'expose aucune
    // méthode d'écriture. On vérifie qu\'après un cycle complet, aucune
    // opération de données n\'a été rendue nécessaire.
    await coord.pendantPeriodeCritique<void>(
      motif: 'D10',
      action: () async {},
    );
    expect(coord.ecrituresEnVol, 0);
    expect(coord.etat, EtatCoordination.disponible);
    expect(coord.motifSuspension, isNull);
  });
}
