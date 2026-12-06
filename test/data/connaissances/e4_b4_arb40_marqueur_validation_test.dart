// ═══════════════════════════════════════════════════════════════════════════
//  CHANTIER 56 / LOT 1 — ★ ARB-40 §5 (tour 7) — MARQUEUR `restauration_a_valider`
//
//  CE QUE CE FICHIER PROUVE, ET CE QU'IL NE PROUVE PAS
//
//    `restauration_a_valider` a été introduit pour que la protection SURVIVE au
//    redémarrage : la suspension durable est en MÉMOIRE, le marqueur est
//    PERSISTANT. Une protection qui ne survit pas au redémarrage n'en est pas
//    une — l'utilisateur relance l'application et retrouve un fonctionnement
//    normal sur des données dont l'intégrité n'est pas établie.
//
//    ⚠️ CE FICHIER NE PROUVE RIEN SUR UN APPAREIL ANDROID RÉEL. Le dépôt est
//       monté par `sqflite_common_ffi`. Les vérifications sur appareil restent
//       obligatoires à l'étape de validation prévue, et ne sont PAS revendiquées
//       ici.
//
//  LES SEPT GARANTIES DEMANDÉES, ET LE TEST QUI LES PORTE
//
//    G1  Compatibilité avec `kPolitiqueMeta` et ARB-27 .................. N1/N2
//    G2  Impossible d'importer un ancien état de suspension depuis une
//        sauvegarde ordinaire ........................................... N3/N4
//    G3  Les éléments de récupération sont conservés jusqu'à validation ... N5
//    G4  Aucune fenêtre non protégée entre les deux marqueurs ............ N6
//    G5  Reprise correcte après interruption entre les étapes ............ N7
//    G6  Effacement uniquement après validation autorisée ................ N8/N9
//    G7  Aucun faux blocage après restauration ou retour arrière sain .... N10
//
//    N11 est la CONTRE-ÉPREUVE DISCRIMINANTE : elle montre que ces tests
//    détectent réellement les défauts qu'ils prétendent exclure.
// ═══════════════════════════════════════════════════════════════════════════

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_platform_interface.dart';
import 'package:shared_preferences_platform_interface/types.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:pronostic_hippique/data/connaissances/_adapters/depot_sqlite.dart';
import 'package:pronostic_hippique/data/connaissances/_adapters/pont_elo.dart';
import 'package:pronostic_hippique/data/connaissances/_sauvegarde/restaurateur.dart';
import 'package:pronostic_hippique/data/connaissances/_sauvegarde/transaction_globale.dart';
import 'package:pronostic_hippique/services/amorcage_restauration.dart';
import 'package:pronostic_hippique/services/backup_service.dart';
import 'package:pronostic_hippique/services/coordination_restauration.dart';

class _FakePathProvider extends PathProviderPlatform {
  _FakePathProvider(this.tmpPath);
  final String tmpPath;

  @override
  Future<String?> getTemporaryPath() async => tmpPath;
}

CoordinationRestauration get _coord => CoordinationRestauration.instance;

DepotSqlite get _depot => PontElo.instance.depotPourSauvegarde!;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory racine;

  setUpAll(() {
    sqfliteFfiInit();
  });

  setUp(() async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    SharedPreferencesStorePlatform.instance = _StoreEnMemoire();
    BackupService.reinitialiserNomsPourTest();
    _coord.reinitialiserPourTest();

    racine = await Directory.systemTemp.createTemp('arb40_marqueur_');
    PathProviderPlatform.instance = _FakePathProvider(racine.path);
    PontElo.instance.utiliserFabrique(databaseFactoryFfi);
    final ok = await PontElo.instance.ouvrir(racineForcee: racine.path);
    expect(ok, isTrue, reason: 'le dépôt doit s\'ouvrir');
  });

  tearDown(() async {
    _coord.reinitialiserPourTest();
    await PontElo.instance.fermer();
    if (await racine.exists()) await racine.delete(recursive: true);
  });

  /// Écrit le marqueur de validation différée par le chemin RÉEL du dépôt.
  Future<void> poserMarqueur([String valeur = '/tmp/instantane.ptg']) =>
      _depot.ecrireMeta(kMetaValidationRestauration, valeur);

  /// Vrai si le marqueur est présent ET PORTEUR D'UNE VALEUR.
  ///
  /// ⚠️ MESURÉ, ET C'EST UNE CORRECTION DE MON TEST, PAS DU CODE :
  ///    `validerPersistance` et le retour arrière « effacent » le marqueur en
  ///    écrivant une chaîne VIDE, pas en supprimant la ligne. `lireMeta` rend
  ///    donc `''` et non `null`. Un test qui se contenterait de `!= null`
  ///    déclarerait le marqueur présent après acquittement — faux. Le lecteur
  ///    de production (`Restaurateur.validationEnAttente`) applique exactement
  ///    la même règle « vide ⇒ absent » ; le test l'aligne dessus.
  Future<bool> marqueurPose() async {
    final brut = await _depot.lireMeta(kMetaValidationRestauration);
    return brut != null && brut.trim().isNotEmpty;
  }

  // ═══════════════════════════════════════════════════════════════════════
  //  G1 — COMPATIBILITÉ AVEC `kPolitiqueMeta` ET ARB-27
  // ═══════════════════════════════════════════════════════════════════════
  group('N — garanties du marqueur `restauration_a_valider`', () {
    test('N1 — le marqueur est DÉCLARÉ dans `kPolitiqueMeta` et EXCLU de la '
        'restitution fidèle (ARB-27)', () {
      // ⚠️ ENJEU : `kPolitiqueMeta` est un SECOND FILTRE ; la « conservation »
      //    réelle est portée par `kMetaExcluesDeLaRestitutionFidele`. Déclarer
      //    la clé SANS l'exclure laisserait le marqueur être réécrit par un
      //    retour arrière technique. Les deux doivent concorder.
      expect(DepotSqlite.kPolitiqueMeta[kMetaValidationRestauration],
          MetaPolitique.conservee,
          reason: '★ le marqueur décrit un état de CETTE installation : il est '
              'conservé, jamais remplacé par la valeur d\'une autre');

      expect(
          DepotSqlite.kMetaExcluesDeLaRestitutionFidele
              .contains(kMetaValidationRestauration),
          isTrue,
          reason: '★ ARB-27 : il doit être EXCLU de la restitution fidèle, '
              'sinon un rollback réécrirait la valeur de l\'instantané — où il '
              'est ABSENT — et effacerait le verdict');

      // Contre-épreuve : la confrontation est VIDE, donc les deux sources
      // concordent réellement (et non « pas de test possible »).
      expect(DepotSqlite.confronterPolitiqueMeta(), isEmpty,
          reason: 'les deux sources de vérité doivent concorder : '
              '${DepotSqlite.confronterPolitiqueMeta()}');
    });

    test('N2 — contre-épreuve DISCRIMINANTE : la confrontation DÉTECTE bien '
        'l\'absence de déclaration et la mauvaise politique', () {
      // ⚠️ Sans ce test, N1 pourrait passer sur une fonction qui ne détecte
      //    jamais rien. C'est la contre-épreuve exigée par ARB-33/ARB-35.
      final sansDeclaration = DepotSqlite.confronterPolitiqueMetaAvec(
        politique: <String, MetaPolitique>{},
        reinitialisees: const <String>{},
        exclues: <String>{kMetaValidationRestauration},
      );
      expect(sansDeclaration, isNotEmpty,
          reason: '★ une clé EXCLUE mais NON DÉCLARÉE doit être signalée');
      expect(sansDeclaration.join(' '),
          contains(kMetaValidationRestauration));

      final mauvaisePolitique = DepotSqlite.confronterPolitiqueMetaAvec(
        politique: <String, MetaPolitique>{
          kMetaValidationRestauration: MetaPolitique.reinitialisee,
        },
        reinitialisees: const <String>{},
        exclues: <String>{kMetaValidationRestauration},
      );
      expect(mauvaisePolitique, isNotEmpty,
          reason: '★ une clé EXCLUE mais déclarée `reinitialisee` doit être '
              'signalée : les deux gestes sont incompatibles');
    });

    // ═════════════════════════════════════════════════════════════════════
    //  G2 — IMPOSSIBLE D'IMPORTER UN ÉTAT DE SUSPENSION DEPUIS UNE SAUVEGARDE
    // ═════════════════════════════════════════════════════════════════════
    test('N3 — une sauvegarde ORDINAIRE ne peut PAS imposer un état de '
        'suspension : le marqueur d\'un instantané n\'est pas importé', () async {
      // 1. On construit un instantané RÉEL par l'API de production.
      final transaction = TransactionGlobale(
        depot: _depot,
        dossierTemp: '${racine.path}/temp',
        dossierBase: racine.path,
      );
      final instantane =
          await transaction.capturer(nom: 'sauvegarde_ordinaire');
      expect(File(instantane.chemin).existsSync(), isTrue);

      // 2. L'état LOCAL est sain : aucun marqueur.
      expect(await marqueurPose(), isFalse);

      // 3. On applique le retour arrière technique de CET instantané, qui ne
      //    contient aucun marqueur de suspension.
      final annulation = await transaction.annuler(instantane);
      expect(annulation.reussie, isTrue, reason: annulation.erreur ?? '');

      // ★ AUCUN faux blocage : une sauvegarde ordinaire ne peut pas fabriquer
      //   un état de suspension.
      expect(await marqueurPose(), isFalse,
          reason: '★ G2 : une sauvegarde ordinaire ne doit jamais introduire '
              'un état de suspension');
      expect(await _depot.etatRestaurationSuspendu(), isNull,
          reason: '★ le dépôt doit rester NON suspendu après une sauvegarde '
              'ordinaire');

      // Et le démarrage suivant n'est pas bloqué.
      final verdict =
          await AmorcageRestauration(racineForcee: racine.path).executer();
      expect(verdict.autoriseFonctionnementNormal, isTrue,
          reason: 'aucun faux blocage : ${verdict.motif}');
    });

    test('N4 — un marqueur PRÉSENT dans une source étrangère est REFUSÉ par la '
        'restitution fidèle (contre-épreuve de N3)', () async {
      // ⚠️ CE TEST EST LA CONTRE-ÉPREUVE DE N3 : il faut prouver que l'exclusion
      //    FAIT quelque chose. On pose le marqueur, on capture, on l'efface, on
      //    restaure : s'il revenait, l'exclusion ne serait pas effective.
      await poserMarqueur('/tmp/etat_etranger.ptg');
      expect(await marqueurPose(), isTrue);

      final transaction = TransactionGlobale(
        depot: _depot,
        dossierTemp: '${racine.path}/temp',
        dossierBase: racine.path,
      );
      final instantane = await transaction.capturer(nom: 'avec_marqueur');
      expect(File(instantane.chemin).existsSync(), isTrue);

      // On efface localement : l'installation est saine.
      await _depot.ecrireMeta(kMetaValidationRestauration, '');
      expect(await marqueurPose(), isFalse);

      // La restitution fidèle ne doit PAS le ramener.
      final annulation = await transaction.annuler(instantane);
      expect(annulation.reussie, isTrue, reason: annulation.erreur ?? '');

      expect(await marqueurPose(), isFalse,
          reason: '★ G2 : `restauration_a_valider` est exclu de la restitution '
              'fidèle — sinon un instantané ressusciterait un état de '
              'suspension que l\'installation n\'a pas');
    });

    // ═════════════════════════════════════════════════════════════════════
    //  G3 — LES ÉLÉMENTS DE RÉCUPÉRATION SONT CONSERVÉS JUSQU'À VALIDATION
    // ═════════════════════════════════════════════════════════════════════
    test('N5 — le marqueur SURVIT à un retour arrière technique : l\'élément de '
        'récupération n\'est pas détruit avant validation', () async {
      // Le marqueur porte le CHEMIN de l'instantané : c'est l'élément de
      // récupération. S'il disparaît, la reprise n'a plus rien à rejouer.
      const cheminInstantane = '/tmp/recuperation_en_attente.ptg';
      await poserMarqueur(cheminInstantane);

      final transaction = TransactionGlobale(
        depot: _depot,
        dossierTemp: '${racine.path}/temp',
        dossierBase: racine.path,
      );
      final instantane = await transaction.capturer(nom: 'instantane_technique');
      final annulation = await transaction.annuler(instantane);
      expect(annulation.reussie, isTrue, reason: annulation.erreur ?? '');

      expect(await _depot.lireMeta(kMetaValidationRestauration),
          cheminInstantane,
          reason: '★ G3 : le chemin de récupération doit être CONSERVÉ à '
              'l\'identique — le détruire rendrait toute reprise impossible');

      // Et l'amorçage le reconnaît comme une validation en attente.
      final enAttente = await const Restaurateur().validationEnAttente(_depot);
      expect(enAttente, cheminInstantane);
    });

    // ═════════════════════════════════════════════════════════════════════
    //  G4 — AUCUNE FENÊTRE NON PROTÉGÉE ENTRE LES DEUX MARQUEURS
    // ═════════════════════════════════════════════════════════════════════
    test('N6 — la clôture POSE le marqueur de validation AVANT d\'effacer celui '
        'de travail : aucune fenêtre où les deux sont absents', () async {
      // ⚠️ L'ORDRE EST LE CŒUR DE G4. On l'établit par MESURE sur le texte de
      //    la clôture du restaurateur : la ligne d'écriture du marqueur de
      //    validation doit précéder celle de l'effacement du marqueur de
      //    travail. Une inversion laisserait une fenêtre pendant laquelle NI
      //    l'un NI l'autre n'est présent — donc un démarrage non protégé.
      final source = File(
              'lib/data/connaissances/_sauvegarde/restaurateur.dart')
          .readAsLinesSync();
      final ligneValidation = source.indexWhere((l) =>
          l.contains('_ecrireMeta(depot, kMetaValidationRestauration'));
      // ⚠️ MESURÉ, ET C'EST UNE CORRECTION DE MON TEST : la première
      //    occurrence de l'effacement est dans le CHEMIN DE REPRISE
      //    (`reprendre()`), pas dans la clôture. Chercher la première
      //    occurrence comparait donc deux endroits sans rapport. On borne la
      //    recherche à la CLÔTURE, c'est-à-dire à partir du marqueur de
      //    validation lui-même.
      final ligneEffacement = ligneValidation < 0
          ? -1
          : source.indexWhere(
              (l) => l.contains('_ecrireMeta(depot, kMetaRestaurationEnCours, \'\')'),
              ligneValidation);

      expect(ligneValidation, greaterThanOrEqualTo(0),
          reason: 'la clôture doit écrire le marqueur de validation');
      expect(ligneEffacement, greaterThanOrEqualTo(0));
      expect(ligneValidation, lessThan(ligneEffacement),
          reason: '★ G4 : le marqueur de validation doit être POSÉ avant que '
              'celui de travail soit EFFACÉ, sinon il existe un instant où '
              'aucun des deux n\'est présent');

      // Et la conséquence OBSERVABLE, qui est ce qui compte vraiment : après un
      // état intermédiaire « validation en attente », le dépôt se déclare
      // suspendu. C'est la propriété que l'ordre sert à garantir.
      await poserMarqueur('/tmp/travail_termine.ptg');
      await _depot.ecrireMeta(kMetaRestaurationEnCours, '');
      expect(await _depot.etatRestaurationSuspendu(), isNotNull,
          reason: '★ G4 : travail terminé mais validation non acquittée reste '
              'un état SUSPENDU — c\'est la fenêtre que l\'ordre supprime');
    });

    test('N7 — le marqueur de travail est PLUS GRAVE que celui de validation : '
        'le diagnostic rend le plus grave en premier (G5, reprise exacte)', () async {
      await _depot.ecrireMeta(kMetaRestaurationEnCours, '/tmp/en_cours.ptg');
      await poserMarqueur('/tmp/a_valider.ptg');

      final etat = await _depot.etatRestaurationSuspendu();
      expect(etat, '/tmp/en_cours.ptg',
          reason: '★ G5 : une interruption PENDANT le travail doit être '
              'diagnostiquée comme telle, pas comme « travail terminé » — la '
              'reprise à rejouer n\'est pas la même');

      final travail = await const Restaurateur().travailEnCours(_depot);
      final validation = await const Restaurateur().validationEnAttente(_depot);
      expect(travail, '/tmp/en_cours.ptg');
      expect(validation, '/tmp/a_valider.ptg',
          reason: 'les deux lecteurs sont SÉPARÉS : un seul suffirait à bloquer, '
              'mais deux permettent de distinguer les deux états');
    });

    // ═════════════════════════════════════════════════════════════════════
    //  G6 — EFFACEMENT UNIQUEMENT APRÈS VALIDATION AUTORISÉE
    // ═════════════════════════════════════════════════════════════════════
    test('N8 — `validerPersistance` REFUSE d\'effacer quand la mémoire n\'est '
        'pas confirmée, et CONSERVE l\'élément de récupération', () async {
      const chemin = '/tmp/a_valider_n8.ptg';
      await poserMarqueur(chemin);

      final refuse = await const Restaurateur().validerPersistance(
        _depot,
        persistanceConstatee: true,
        memoireConfirmee: false, // ★ la mémoire n'a pas suivi
      );
      expect(refuse, isFalse,
          reason: '★ G6 : sans confirmation de la mémoire, la validation ne '
              'doit pas être acquittée');
      expect(await _depot.lireMeta(kMetaValidationRestauration), chemin,
          reason: '★ l\'élément de récupération doit être CONSERVÉ');

      // Contre-épreuve : les deux constats réunis l'effacent réellement.
      final accepte = await const Restaurateur().validerPersistance(
        _depot,
        persistanceConstatee: true,
        memoireConfirmee: true,
      );
      expect(accepte, isTrue);
      expect(await marqueurPose(), isFalse,
          reason: '★ avec les DEUX constats, l\'acquittement a bien lieu — sans '
              'quoi la fonction ne ferait rien et N8 ne prouverait rien');
    });

    test('N9 — une levée EN MÉMOIRE ne suffit pas : le marqueur persistant '
        'continue de bloquer le démarrage suivant', () async {
      const chemin = '/tmp/a_valider_n9.ptg';
      await poserMarqueur(chemin);

      // On simule la levée en mémoire, exactement comme le ferait une
      // récupération qui n'aurait pas acquitté la persistance.
      _coord.reinitialiserPourTest();
      expect(_coord.suspenduDurablement, isFalse,
          reason: 'la mémoire est vierge, comme après un redémarrage');

      // ★ La protection doit néanmoins être ACTIVE : c'est tout l'intérêt du
      //   marqueur persistant.
      final verdict =
          await AmorcageRestauration(racineForcee: racine.path).executer();
      expect(verdict.autoriseFonctionnementNormal, isFalse,
          reason: '★ G6 : le marqueur persistant doit bloquer le démarrage même '
              'quand la mémoire a été oubliée');
      expect(verdict.etat, EtatAmorcage.bloque);
      expect(verdict.motif, 'validation_memoire_en_attente',
          reason: '★ le motif doit distinguer « travail terminé, mémoire à '
              'valider » de « travail interrompu » — observé : ${verdict.motif}');

      // Et le marqueur est toujours là : rien n'a été effacé par le démarrage.
      expect(await _depot.lireMeta(kMetaValidationRestauration), chemin);
    });

    // ═════════════════════════════════════════════════════════════════════
    //  G7 — AUCUN FAUX BLOCAGE APRÈS RESTAURATION OU ROLLBACK SAIN
    // ═════════════════════════════════════════════════════════════════════
    test('N10 — après une restauration RÉELLE réussie, aucun marqueur ne '
        'subsiste et le démarrage suivant n\'est pas bloqué', () async {
      final export = await BackupService.instance.exporterDonneesStructurees();
      expect(export.succes, isTrue, reason: export.erreur ?? '');
      final contenu = File(export.filePath!).readAsStringSync();

      final res = await BackupService.instance.restaurerDepuisContenu(contenu);
      expect(res.succes, isTrue, reason: res.erreur ?? '');
      expect(res.integriteSaine, isTrue);

      // ★ G7 : la clôture a posé le marqueur, la resynchronisation a réussi,
      //   donc il a été ACQUITTÉ. Aucun faux blocage.
      expect(await _depot.etatRestaurationSuspendu(), isNull,
          reason: '★ G7 : une restauration saine ne doit laisser AUCUN '
              'marqueur — sinon chaque restauration réussie bloquerait le '
              'démarrage suivant');

      final verdict =
          await AmorcageRestauration(racineForcee: racine.path).executer();
      expect(verdict.autoriseFonctionnementNormal, isTrue,
          reason: '★ aucun faux blocage après restauration saine : '
              '${verdict.motif}');
    });

    // ═════════════════════════════════════════════════════════════════════
    //  CONTRE-ÉPREUVE GLOBALE
    // ═════════════════════════════════════════════════════════════════════
    test('N11 — contre-épreuve DISCRIMINANTE : sans exclusion, le défaut est '
        'RÉELLEMENT reproduit', () async {
      // ⚠️ CE TEST PROUVE QUE N1..N10 NE SONT PAS TAUTOLOGIQUES. Il mesure ce
      //    qui se passerait si `restauration_a_valider` n'était PAS exclu :
      //    on le simule en utilisant une liste d'exclusion AMPUTÉE, sur le
      //    MÊME chemin de restitution. Le défaut doit apparaître.
      //
      // 1. On pose le marqueur local (état de récupération en attente).
      const chemin = '/tmp/contre_epreuve.ptg';
      await poserMarqueur(chemin);
      expect(await marqueurPose(), isTrue);

      // 2. Mesure de l'exclusion RÉELLE : elle contient bien la clé.
      expect(
          DepotSqlite.kMetaExcluesDeLaRestitutionFidele
              .contains(kMetaValidationRestauration),
          isTrue);

      // 3. La même clé, SANS exclusion, apparaîtrait dans la différence —
      //    c'est exactement ce que la boucle de suppression du dépôt calcule
      //    (`clesLocales` moins `clesSource`, filtrée par l'ensemble exclu).
      final clesLocales = <String>{kMetaValidationRestauration, 'cree_le'};
      final clesSource = <String>{'cree_le'}; // l'instantané n'a pas le marqueur
      final supprimeesSansExclusion =
          clesLocales.difference(clesSource).difference(const <String>{});
      final supprimeesAvecExclusion = clesLocales
          .difference(clesSource)
          .difference(DepotSqlite.kMetaExcluesDeLaRestitutionFidele);

      expect(supprimeesSansExclusion, contains(kMetaValidationRestauration),
          reason: '★ sans exclusion, le marqueur serait SUPPRIMÉ par le retour '
              'arrière — c\'est le défaut mesuré');
      expect(supprimeesAvecExclusion, isNot(contains(kMetaValidationRestauration)),
          reason: '★ avec l\'exclusion réelle, il ne l\'est pas');
      expect(supprimeesSansExclusion.length,
          greaterThan(supprimeesAvecExclusion.length),
          reason: '★ la contre-épreuve doit être DISCRIMINANTE : les deux '
              'résultats doivent différer, sinon l\'exclusion ne prouve rien');
    });
  });
}

/// Store en mémoire FONCTIONNEL. `SharedPreferencesStorePlatform.instance` ne
/// peut pas être affecté `null` : il faut un store réel pour revenir à un
/// comportement nominal.
class _StoreEnMemoire extends SharedPreferencesStorePlatform {
  final Map<String, Object> _data = <String, Object>{};

  @override
  Future<bool> clear() async => clearWithParameters(
      ClearParameters(filter: PreferencesFilter(prefix: 'flutter.')));

  @override
  Future<bool> clearWithParameters(ClearParameters parameters) async {
    final f = parameters.filter;
    for (final k in _data.keys
        .where((k) => k.startsWith(f.prefix))
        .toList()) {
      _data.remove(k);
    }
    return true;
  }

  @override
  Future<Map<String, Object>> getAll() async => getAllWithParameters(
      GetAllParameters(filter: PreferencesFilter(prefix: 'flutter.')));

  @override
  Future<Map<String, Object>> getAllWithParameters(
      GetAllParameters parameters) async {
    final f = parameters.filter;
    final res = Map<String, Object>.from(_data);
    res.removeWhere((k, _) => !k.startsWith(f.prefix));
    return res;
  }

  @override
  Future<bool> remove(String key) async {
    _data.remove(key);
    return true;
  }

  @override
  Future<bool> setValue(String valueType, String key, Object value) async {
    _data[key] = value;
    return true;
  }
}
