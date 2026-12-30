// ═══════════════════════════════════════════════════════════════════════════
//  BLOC 3 / LOT 3 — A14 / T10 : SAUVEGARDE → EFFACEMENT → RESTAURATION RÉELLES
// ═══════════════════════════════════════════════════════════════════════════
//
//  TÉMOIN INDÉPENDANT DU MONTAGE DES ÉCRANS.
//
//  Il n'ouvre AUCUN widget : il passe par le VRAI service de sauvegarde
//  (`BackupService.instance.exporterDonnees()` puis
//  `restaurerDepuisContenu()`), qui est le seul chemin de production. C'est
//  ce qui le rend valable même quand un `Slider` n'est pas constructible
//  dans la zone de test — le défaut mesuré au tour précédent.
//
//  ── CE QUI EST PROUVÉ ─────────────────────────────────────────────────────
//  1. les six préférences d'écran (A14) sont écrites avec six valeurs
//     distinctes, de TROIS TYPES différents ;
//  2. l'export les emporte dans le groupe `profil`, avec leur type ;
//  3. après effacement des six clés, la restauration les ramène TOUTES,
//     avec LEUR TYPE et LEUR VALEUR (pas un type approchant : `int` reste
//     `int`, `double` reste `double`) ;
//  4. `bankroll_capital_v1` (capital de JEU) et `labo_ia_etat_v1` (état du
//     Laboratoire) SURVIVENT, **distincts** : la restauration ne les fusionne
//     avec aucune clé de simulation, ne les duplique pas, ne les écrase pas ;
//  5. le capital de JEU et le capital de SIMULATION sont, après restauration,
//     deux entiers/doubles DIFFÉRENTS portés par deux clés DIFFÉRENTES.
// ═══════════════════════════════════════════════════════════════════════════

import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:pronostic_hippique/services/backup_service.dart';

// ── Les six clés A14 ─────────────────────────────────────────────────────────
const String kMiseBt = 'progression_mise_bt_v1';
const String kTypePari = 'progression_type_pari_v1';
const String kNbJours = 'progression_nb_jours_v1';
const String kFiltreDebut = 'profil_filtre_date_debut_v1';
const String kFiltreFin = 'profil_filtre_date_fin_v1';
const String kCapitalSimulation = 'best_bet_capital_simulation_v1';

// ── Les deux clés EXISTANTES qui ne doivent pas être dupliquées ni confondues
const String kCapitalJeu = 'bankroll_capital_v1';
const String kEtatLabo = 'labo_ia_etat_v1';

const List<String> kLes6 = <String>[
  kMiseBt,
  kTypePari,
  kNbJours,
  kFiltreDebut,
  kFiltreFin,
  kCapitalSimulation,
];

class _FakePathProvider extends PathProviderPlatform {
  _FakePathProvider(this.chemin);
  final String chemin;
  @override
  Future<String?> getApplicationDocumentsPath() async => chemin;
  @override
  Future<String?> getApplicationSupportPath() async => chemin;
  @override
  Future<String?> getTemporaryPath() async => chemin;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('T10 — exporter, effacer les six clés, restaurer : les six reviennent '
      'avec leur TYPE et leur VALEUR, et les deux clés existantes restent '
      'distinctes', () async {
    final Directory tmp = Directory.systemTemp.createTempSync('a14_t10_');
    addTearDown(() {
      try {
        tmp.deleteSync(recursive: true);
      } catch (_) {}
    });
    PathProviderPlatform.instance = _FakePathProvider(tmp.path);

    // ── ① Semis : six valeurs DISTINCTES, de TROIS types différents ───────
    //    Chaque valeur est choisie pour être reconnaissable sans ambiguïté.
    SharedPreferences.setMockInitialValues(<String, Object>{
      kMiseBt: 37.0, //            double  (≠ 37 int volontairement)
      kTypePari: 'Couplé Gagnant', // String
      kNbJours: 60, //              int
      kFiltreDebut: '2026-03-01T00:00:00.000', // String ISO 8601
      kFiltreFin: '2026-04-30T00:00:00.000', //   String ISO 8601
      kCapitalSimulation: 1750.0, // double
      // Les deux clés EXISTANTES, avec des valeurs qui ne doivent pas bouger.
      kCapitalJeu: 480.0,
      kEtatLabo: '{"version":1,"discipline":"Trot Attelé","anse":0.6}',
    });
    SharedPreferences.resetStatic();

    // ── Témoin de non-vacuité : les huit clés sont là AVANT l'export ──────
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    for (final String cle in <String>[...kLes6, kCapitalJeu, kEtatLabo]) {
      expect(prefs.get(cle), isNotNull,
          reason: 'TÉMOIN : `$cle` doit être présente avant l\'export');
    }
    // Les trois types sont bien distincts au départ (sinon le test serait
    // vacant : un int relu comme double ne prouverait rien).
    expect(prefs.get(kMiseBt), isA<double>(),
        reason: 'TÉMOIN : la mise est un double');
    expect(prefs.get(kNbJours), isA<int>(),
        reason: 'TÉMOIN : la période est un int');
    expect(prefs.get(kTypePari), isA<String>(),
        reason: 'TÉMOIN : la stratégie est une String');

    // ── ② EXPORT par le vrai service ──────────────────────────────────────
    final ExportResult res = await BackupService.instance.exporterDonnees();
    expect(res.succes, isTrue,
        reason: '★ l\'export doit réussir : ${res.erreur}');
    expect(res.filePath, isNotNull, reason: '★ un fichier doit être écrit');
    final File fichier = File(res.filePath!);
    expect(fichier.existsSync(), isTrue,
        reason: '★ le fichier de sauvegarde existe réellement sur le disque');

    final String contenu = fichier.readAsStringSync();
    final Map<String, dynamic> data =
        json.decode(contenu) as Map<String, dynamic>;

    // ── ③ Le fichier porte les six clés, dans le groupe `profil` ──────────
    final Map<String, dynamic> profil = data['profil'] as Map<String, dynamic>;
    for (final String cle in kLes6) {
      expect(profil.keys, contains(cle),
          reason: '★ `$cle` doit être dans le groupe `profil` du backup');
    }
    // ...et les deux clés existantes restent DANS LEUR GROUPE D'ORIGINE :
    // `bankroll_capital_v1` dans `profil`, `labo_ia_etat_v1` dans `laboIA`.
    // (Vérifié plus bas par relecture après restauration ; le contrôle de
    //  groupe ici évite de croire qu'A14 les aurait déplacées.)
    expect(profil.keys, contains(kCapitalJeu),
        reason: '★ `$kCapitalJeu` reste dans le groupe `profil`');
    final Map<String, dynamic> laboIA =
        data['laboIA'] as Map<String, dynamic>;
    expect(laboIA.keys, contains(kEtatLabo),
        reason: '★ `$kEtatLabo` reste dans le groupe `laboIA` du backup');

    // Le TYPE exporté est celui de la valeur (enveloppe `{type, value}`).
    expect((profil[kMiseBt] as Map)['type'], 'double',
        reason: '★ la mise est exportée comme double');
    expect((profil[kNbJours] as Map)['type'], 'int',
        reason: '★ la période est exportée comme int');
    expect((profil[kTypePari] as Map)['type'], 'String',
        reason: '★ la stratégie est exportée comme String');
    expect((profil[kCapitalSimulation] as Map)['type'], 'double',
        reason: '★ le capital de simulation est exporté comme double');
    expect((profil[kFiltreDebut] as Map)['type'], 'String',
        reason: '★ la borne basse est exportée comme String');

    // Aucune des six clés n'apparaît DEUX fois dans le fichier : on compte les
    // occurrences de chaque nom dans le JSON complet.
    for (final String cle in kLes6) {
      final int occurrences = cle.allMatches(contenu).length;
      expect(occurrences, 1,
          reason: '★ `$cle` ne doit apparaître qu\'une fois dans le backup '
              '(mesuré : $occurrences)');
    }

    // ── ④ EFFACEMENT des six clés dans le stockage de test ────────────────
    for (final String cle in kLes6) {
      final bool ok = await prefs.remove(cle);
      expect(ok, isTrue, reason: 'effacement de `$cle` confirmé');
    }
    for (final String cle in kLes6) {
      expect(prefs.get(cle), isNull,
          reason: 'TÉMOIN : `$cle` doit être ABSENTE avant la restauration');
    }
    // Témoin de périmètre : les deux clés existantes sont, elles, toujours là.
    expect(prefs.get(kCapitalJeu), isNotNull,
        reason: 'TÉMOIN : le capital de jeu n\'a pas été effacé par le montage');
    expect(prefs.get(kEtatLabo), isNotNull,
        reason: 'TÉMOIN : l\'état du Laboratoire n\'a pas été effacé');

    // ── ⑤ RESTAURATION par le vrai chemin ─────────────────────────────────
    final ImportResult imp =
        await BackupService.instance.restaurerDepuisContenu(contenu);
    expect(imp.succes, isTrue,
        reason: '★ la restauration doit réussir : ${imp.erreur}');
    // Le compteur de clés profil restaurées doit avoir bougé de AU MOINS six.
    expect(imp.nbProfil, greaterThanOrEqualTo(6),
        reason: '★ au moins les six clés profil doivent être comptées '
            'restaurées (mesuré : ${imp.nbProfil})');

    // ── ⑥ Les six clés sont revenues, avec LEUR TYPE et LEUR VALEUR ───────
    for (final String cle in kLes6) {
      expect(prefs.get(cle), isNotNull,
          reason: '★ `$cle` doit être restaurée depuis le backup');
    }
    // Type + valeur, une par une (aucun « à peu près »).
    expect(prefs.get(kMiseBt), isA<double>(),
        reason: '★ la mise restaurée est un double, pas un int');
    expect(prefs.getDouble(kMiseBt), 37.0,
        reason: '★ la mise restaurée vaut 37.0');
    expect(prefs.get(kNbJours), isA<int>(),
        reason: '★ la période restaurée est un int');
    expect(prefs.getInt(kNbJours), 60,
        reason: '★ la période restaurée vaut 60');
    expect(prefs.getString(kTypePari), 'Couplé Gagnant',
        reason: '★ la stratégie restaurée est « Couplé Gagnant »');
    expect(prefs.getString(kFiltreDebut), '2026-03-01T00:00:00.000',
        reason: '★ la borne basse restaurée est identique');
    expect(prefs.getString(kFiltreFin), '2026-04-30T00:00:00.000',
        reason: '★ la borne haute restaurée est identique');
    expect(prefs.get(kCapitalSimulation), isA<double>(),
        reason: '★ le capital de simulation restauré est un double');
    expect(prefs.getDouble(kCapitalSimulation), 1750.0,
        reason: '★ le capital de simulation restauré vaut 1750.0');

    // ── ⑦ `bankroll_capital_v1` et `labo_ia_etat_v1` : conservés DISTINCTS
    expect(prefs.getDouble(kCapitalJeu), 480.0,
        reason: '★ le capital de JEU reste 480.0 après restauration');
    expect(prefs.getString(kEtatLabo), contains('"discipline":"Trot Attelé"'),
        reason: '★ l\'état du Laboratoire est restauré intact');

    // Les deux capitaux sont, après restauration, DEUX valeurs différentes
    // portées par DEUX clés différentes : la restauration ne les a pas
    // fusionnés ni fait dériver l'un de l'autre.
    expect(prefs.getDouble(kCapitalJeu),
        isNot(prefs.getDouble(kCapitalSimulation)),
        reason: '★ capital de JEU (480) ≠ capital de SIMULATION (1750) : '
            'la restauration ne les a pas confondus');
    expect(kCapitalJeu, isNot(kCapitalSimulation),
        reason: '★ les deux noms de clés sont distincts par construction');

    // Et aucun doublon de ces deux clés n'a été créé par la restauration.
    final Iterable<String> touesLesCles = prefs.getKeys();
    int compteJeu = 0;
    int compteLabo = 0;
    int compteSimulation = 0;
    for (final String c in touesLesCles) {
      if (c == kCapitalJeu || c.endsWith('.$kCapitalJeu')) compteJeu++;
      if (c == kEtatLabo || c.endsWith('.$kEtatLabo')) compteLabo++;
      if (c == kCapitalSimulation || c.endsWith('.$kCapitalSimulation')) {
        compteSimulation++;
      }
    }
    expect(compteJeu, 1,
        reason: '★ `$kCapitalJeu` n\'existe qu\'une fois après restauration '
            '(mesuré : $compteJeu)');
    expect(compteLabo, 1,
        reason: '★ `$kEtatLabo` n\'existe qu\'une fois après restauration '
            '(mesuré : $compteLabo)');
    expect(compteSimulation, 1,
        reason: '★ `$kCapitalSimulation` n\'existe qu\'une fois après '
            'restauration (mesuré : $compteSimulation)');
  });
}
