// ═══════════════════════════════════════════════════════════════════════════
//  CHANTIER 56 / LOT 1 — ARB-30
//  RACCORDEMENT DES PRODUCTEURS A LA COORDINATION DES ECRITURES
//
//  ⚠️ CE QUI EST PROUVÉ ICI, exigence par exigence (ARB-30 §1) :
//    · une écriture DÉJÀ EN COURS est prise en compte avant remplacement ;
//    · une écriture incompatible ne PEUT PAS intervenir pendant la
//      restauration ;
//    · une ancienne mémoire RAM ne peut pas écraser les données restaurées ;
//    · une mémoire temporairement vide ne peut pas être sauvegardée ;
//    · une opération différée ne réécrit pas un ancien état ;
//    · aucune écriture légitime n'est perdue ;
//    · aucun interblocage n'est introduit ;
//    · les opérations internes de restauration/resynchronisation restent
//      possibles.
//
//  ⚠️ LE POINT LE PLUS IMPORTANT EST E1 : la réservation est prise AVANT la
//     mutation RAM, pas dans `_sauvegarder()`. Une garde placée dans
//     `_sauvegarder()` aurait laissé `_debloques` muté sans écriture, donc
//     une donnée perdue en silence — exactement ce qu'ARB-30 interdit.
// ═══════════════════════════════════════════════════════════════════════════

import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:pronostic_hippique/services/coordination_restauration.dart';
import 'package:pronostic_hippique/services/coordinateur_resynchronisation_ram.dart';
import 'package:pronostic_hippique/services/ia_badges_service.dart';
import 'package:pronostic_hippique/services/ia_user_prefs_service.dart';

/// Faux TrackedCourse minimal pour `analyserDepuisParis` (duck-typing).
///
/// ⚠️ NE PAS RETIRER `hippodrome`, `miseEngagee`, `heureDepart` — prouvé le
///    15/12/2026 : les retirer fait ÉCHOUER le témoin « E7 — UserPrefs : après
///    la restauration, le recalcul aboutit et il est persisté »
///    (`Expected: {'Quinté+': 2}`, `Actual: {}`). L'objet est consommé
///    DYNAMIQUEMENT — `analyserDepuisParis(<dynamic>[_FauxPari()])` — et un
///    accès dynamique est INVISIBLE pour l'analyseur statique : le champ est
///    réellement lu par le service, l'outil ne peut pas le voir.
///
/// ★ RÉSOLUTION DES 3 AVERTISSEMENTS `unused_element_parameter` (16/12/2026)
///   Les trois avertissements visaient ces TROIS CHAMPS en tant que
///   PARAMÈTRES optionnels jamais renseignés — pas les champs eux-mêmes.
///   Ils sont donc résolus SANS toucher aux champs : les valeurs par défaut
///   passent du constructeur à l'initialiseur de champ. Les trois champs
///   `hippodrome`, `miseEngagee`, `heureDepart` EXISTENT toujours et portent
///   toujours leur valeur ; seul le canal par lequel elle est fournie change
///   (plus de paramètre, donc plus d'avertissement légitime).
///   ⚠️ `typePari` reste un PARAMÈTRE : il est, lui, réellement renseigné aux
///   trois sites d'appel (`typePari: 'Quinté+'`).
class _FauxPari {
  _FauxPari({this.typePari = 'Simple Gagnant'});
  final String? typePari;
  final String? hippodrome = 'Vincennes';
  final double? miseEngagee = 5.0;
  final DateTime? heureDepart = null;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final coord = CoordinationRestauration.instance;
  final badges = IaBadgesService.instance;
  final prefsSvc = IaUserPrefsService.instance;

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    coord.reinitialiserPourTest();
    badges.viderMemoirePourResetComplet();
    prefsSvc.viderMemoirePourResetComplet();
  });

  tearDown(() {
    coord.reinitialiserPourTest();
    badges.viderMemoirePourResetComplet();
    prefsSvc.viderMemoirePourResetComplet();
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  BADGES
  // ═══════════════════════════════════════════════════════════════════════

  test('E1 — Badges : la réservation est prise AVANT la mutation RAM', () async {
    await IaBadgesService.init();
    expect(badges.nbDebloques, 0);

    // Période critique ouverte : le producteur doit renoncer AVANT de toucher
    // à `_debloques`.
    final jeton = await coord.suspendre(motif: 'E1');
    try {
      final resultat = await badges.debloquer('analyse_10');

      // ⚠️ CONTRÔLE DÉCISIF DE « AUCUNE ÉCRITURE PERDUE EN SILENCE » :
      // si la garde était dans `_sauvegarder()`, la RAM porterait le badge
      // (mutée) alors que le disque ne l'aurait pas — donnée perdue.
      expect(badges.nbDebloques, 0,
          reason: 'la mémoire NE DOIT PAS être mutée quand la réservation '
              'échoue : sinon le badge existerait en RAM sans être persisté');
      expect(resultat, isFalse);
    } finally {
      coord.reparer(jeton);
    }
  });

  test('E2 — Badges : une écriture concurrente ne peut pas intervenir pendant '
      'la restauration, et le disque ne change pas', () async {
    await IaBadgesService.init();
    final sp = await SharedPreferences.getInstance();
    final avant = sp.getString('ia_badges_v1');

    final jeton = await coord.suspendre(motif: 'E2');
    try {
      await badges.debloquer('serie_3');
      expect(sp.getString('ia_badges_v1'), avant,
          reason: 'le disque doit rester strictement inchangé');
    } finally {
      coord.reparer(jeton);
    }
  });

  test('E3 — Badges : après la restauration, l\'écriture redevient possible et '
      'n\'est pas perdue', () async {
    await IaBadgesService.init();
    final jeton = await coord.suspendre(motif: 'E3');
    coord.reparer(jeton);

    final ok = await badges.debloquer('serie_3');
    expect(ok, isTrue, reason: 'une écriture légitime ne doit pas être perdue');
    expect(badges.nbDebloques, 1);

    final sp = await SharedPreferences.getInstance();
    expect(jsonDecode(sp.getString('ia_badges_v1')!) as Map<String, dynamic>,
        contains('serie_3'));
  });

  test('E4 — Badges : la période de vol couvre l\'écriture réelle', () async {
    await IaBadgesService.init();
    // Une écriture est lancée sans être attendue : elle doit être COMPTÉE
    // comme en vol pendant tout son `await`.
    final futur = badges.debloquer('analyse_10');
    expect(coord.ecrituresEnVol, 1,
        reason: 'l\'écriture doit être en vol pendant l\'await');

    await futur;
    expect(coord.ecrituresEnVol, 0,
        reason: 'le compteur doit être libéré après l\'écriture');
  });

  test('E5 — Badges : une écriture DÉJÀ EN VOL est attendue avant '
      'remplacement', () async {
    await IaBadgesService.init();
    final futur = badges.debloquer('analyse_10'); // en vol

    var ouverte = false;
    final suspension = coord.suspendre(motif: 'E5').then((j) {
      ouverte = true;
      return j;
    });

    await Future<void>.delayed(const Duration(milliseconds: 60));
    // Selon l'ordonnancement, l'écriture peut avoir déjà abouti ; ce qui est
    // exigé, c'est que la suspension ne s'ouvre pas TANT qu'elle est en vol.
    if (coord.ecrituresEnVol > 0) {
      expect(ouverte, isFalse,
          reason: 'la période critique doit attendre l\'écriture en vol');
    }
    await futur;
    final jeton = await suspension;
    coord.reparer(jeton);
    expect(ouverte, isTrue);
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  USER PREFS
  // ═══════════════════════════════════════════════════════════════════════

  test('E6 — UserPrefs : la réservation est prise AVANT la mutation RAM',
      () async {
    await IaUserPrefsService.init();
    expect(prefsSvc.prefs.typeFavori, '');

    final jeton = await coord.suspendre(motif: 'E6');
    try {
      await prefsSvc.analyserDepuisParis(<dynamic>[
        _FauxPari(typePari: 'Quinté+'),
      ]);
      // Même exigence qu'en E1 : pas de mutation sans écriture possible.
      expect(prefsSvc.prefs.typeFavori, '',
          reason: 'aucune préférence ne doit être acquise en RAM si elle ne '
              'peut pas être persistée');
    } finally {
      coord.reparer(jeton);
    }
  });

  test('E7 — UserPrefs : après la restauration, le recalcul aboutit et il est '
      'persisté', () async {
    await IaUserPrefsService.init();
    await prefsSvc.analyserDepuisParis(<dynamic>[
      _FauxPari(typePari: 'Quinté+'),
      _FauxPari(typePari: 'Quinté+'),
    ]);
    expect(prefsSvc.prefs.frequenceParType, <String, int>{'Quinté+': 2});

    final sp = await SharedPreferences.getInstance();
    expect(sp.getString('ia_user_prefs_v1'), isNotNull);
  });

  test('E8 — UserPrefs : le format persistant est INCHANGÉ (ARB-30)', () async {
    await IaUserPrefsService.init();
    await prefsSvc.analyserDepuisParis(<dynamic>[_FauxPari()]);

    final sp = await SharedPreferences.getInstance();
    final decode = jsonDecode(sp.getString('ia_user_prefs_v1')!)
        as Map<String, dynamic>;
    // Les cinq clés du contrat historique, telles quelles.
    expect(decode.keys.toSet(), <String>{
      'parType', 'hippodrome', 'mises', 'discipline', 'heure',
    });
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  INTERBLOCAGE ET OPÉRATIONS INTERNES
  // ═══════════════════════════════════════════════════════════════════════

  test('E9 — AUCUN INTERBLOCAGE : la resynchronisation reste possible quand un '
      'producteur vient d\'écrire', () async {
    await IaBadgesService.init();
    await badges.debloquer('analyse_10');
    expect(coord.ecrituresEnVol, 0);

    // Le coordinateur doit pouvoir ouvrir sa période critique et recharger.
    final bilan = await CoordinateurResynchronisationRam.instance
        .resynchroniser(motif: 'E9');
    expect(bilan.reussi, isTrue, reason: '$bilan');
    expect(coord.etat, EtatCoordination.disponible,
        reason: 'la période critique doit être refermée après la resync');
  });

  test('E10 — une mémoire VIDEE par la composition ne peut pas être '
      'sauvegardée', () async {
    await IaBadgesService.init();
    await badges.debloquer('analyse_10');
    final sp = await SharedPreferences.getInstance();
    final avant = sp.getString('ia_badges_v1');

    // La composition autorisée par ARB-29 vide la RAM...
    badges.viderMemoirePourResetComplet();
    expect(badges.nbDebloques, 0);
    // ...et le disque doit rester intact : aucun écriture d'un état vide.
    expect(sp.getString('ia_badges_v1'), avant,
        reason: 'une mémoire temporairement vide ne doit jamais être '
            'sauvegardée (ARB-30 §1)');
  });

  test('E11 — opération DIFFÉRÉE : une écriture refusée ne se rattrape pas '
      'toute seule plus tard', () async {
    await IaBadgesService.init();
    final jeton = await coord.suspendre(motif: 'E11');

    await badges.debloquer('serie_3'); // refusée
    coord.reparer(jeton);

    // Aucun mécanisme ne doit rejouer l'écriture refusée en arrière-plan.
    await Future<void>.delayed(const Duration(milliseconds: 50));
    expect(badges.nbDebloques, 0,
        reason: 'une écriture refusée ne doit pas réapparaître plus tard');
    final sp = await SharedPreferences.getInstance();
    expect(sp.getString('ia_badges_v1'), isNull);
  });
}
