// Entrée réelle du widget. Fixtures DTC1 et écritures de données de test É9.
// Le calcul des deux lignes, des auras et du verrou est celui du projet.
import 'dart:convert';
import 'dart:io';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:pronostic_hippique/services/widget_service.dart';
import 'package:pronostic_hippique/data/connaissances/_adapters/pont_elo.dart';
import 'package:pronostic_hippique/models/zt_models.dart';
import 'package:pronostic_hippique/services/adaptateur_identite_t0.dart';
import 'package:pronostic_hippique/services/ia_memory_service.dart';
import 'package:pronostic_hippique/services/ia_pronostic_engine.dart';
import 'package:pronostic_hippique/services/projection_pronostics_pmu.dart';
import 'package:pronostic_hippique/services/raccordement_cycle_t0.dart';
import 'package:pronostic_hippique/services/source_projections.dart';
import 'package:pronostic_hippique/services/coordination_restauration.dart';

String _fmt(DateTime d) => '${d.day.toString().padLeft(2, '0')}'
    '${d.month.toString().padLeft(2, '0')}'
    '${d.year}';

/// Six partants : les cinq premiers rangs sont réellement disponibles.
ZtPartant _p(int n) => ZtPartant(
      numero: '$n',
      nom: 'CHEVAL_$n',
      driver: 'DRIVER_$n',
      entraineur: 'ENTRAINEUR_$n',
      proprietaire: 'PROPRIETAIRE_$n',
      gains: '${10000 * n}',
      record: '1\'12"${n % 10}',
      musique: '1a2a3a1a5a',
      cote: '${2.5 + n}',
      ageSexe: 'H5',
      poids: 57.0,
      placeDepartInt: n,
      joursRepos: 10 + n,
      hippodromeActuel: 'VINCENNES',
      statsJockeyCsv: 'J$n|15|40|12',
      statsHippodromeCsv: 'V|20|45|15',
      statsEntraineurCsv: 'E$n|12|33|8',
      eloRating: 1500.0 + n * 12.0,
      eloNbCourses: 18,
      eloVariationMois: 3.0,
      statsTerrainCsv: 'bon|6|2|4',
      gainsDernierAn: n * 5000,
      scoreIA: 90.0 - n * 7.0,
      rang: n,
    );

/// Une course À VENIR (départ dans 2 h) à SIX partants, identité authentique.
ZtCourse _courseAVenir(DateTime maintenant) {
  final DateTime depart = maintenant.add(const Duration(hours: 2));
  return ZtCourse(
    numCourse: 1,
    anchor: 'R1C1',
    nom: 'PRIX DETAIL TOP5',
    heure: '${depart.hour.toString().padLeft(2, '0')}'
        ':${depart.minute.toString().padLeft(2, '0')}',
    distance: '2850',
    prix: '60000',
    type: 'Attelé',
    piste: 'Grande piste',
    categorie: 'D',
    isQuinte: true,
    isQuarte: false,
    pronosticZt: const <int>[1, 2, 3],
    partants: List<ZtPartant>.generate(6, (int i) => _p(i + 1)),
    dateStr: _fmt(maintenant),
    nombreDeclaresPartants: 6,
    offreParisPmu: const <String>['E_QUINTE_PLUS'],
    departEpochMs: depart.millisecondsSinceEpoch,
  );
}

class _Impose {
  const _Impose(this.rang, this.differentiel);
  final int rang;
  final double differentiel;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const canal = MethodChannel('com.racepredictor.predict/widget');
  final messager =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  final service = WidgetService.instance;
  final source = SourceProjections.instance;
  final envois = <Map<String, String>>[];
  late DateTime maintenant;
  late ZtCourse c;
  late ZtReunion r;
  var accepter = true;
  setUp(() async {
    accepter = true;
    envois.clear();
    SharedPreferences.setMockInitialValues({});
    source.invaliderTout();
    await IaMemoryService.instance.recharger();
    maintenant = DateTime.now().subtract(const Duration(minutes: 4));
    c = _courseAVenir(maintenant);
    r = ZtReunion(
      code: 'R1',
      lieu: 'VINCENNES',
      discipline: 'Attelé',
      dateStr: c.dateStr,
      courses: [c],
    );
    messager.setMockMethodCallHandler(canal, (appel) async {
      if (appel.method == 'updateWidget') {
        envois.add(Map<String, String>.from(appel.arguments as Map));
        return accepter;
      }
      if (appel.method == 'lireWidgetData') return envois.last;
      return null;
    });
  });
  tearDown(() async {
    messager.setMockMethodCallHandler(canal, null);
    source.invaliderTout();
  });
  test(
    'L9 A28 une réunion non vide sans dépôt arrive au canal sans invention',
    () async {
      await WidgetService.updateFromOpportunities([r]);
      expect(envois, hasLength(1));
      expect(envois.single['widget_etat'], 'indisponible');
      expect(envois.single.containsKey('widget_ia'), isFalse);
    },
  );
  test('L9 programme vide sans valeurs recyclées', () async {
    await service.updateFromReunions([]);
    expect(envois.single['widget_etat'], 'vide');
    expect(envois.single.containsKey('widget_cle'), isFalse);
  });
  test('L9 contradiction de réunion bloquée', () async {
    await service.updateFromReunions([r.copyWith(code: 'R2')]);
    expect(envois.single['widget_etat'], 'identite');
    expect(envois.single.containsKey('widget_cle'), isFalse);
  });
  test('L9 le refus natif est observable', () async {
    accepter = false;
    await expectLater(service.updateFromReunions([]), throwsStateError);
  });
  test('L9 aucune publication en suspension', () async {
    final coord = CoordinationRestauration.instance;
    final jeton = await coord.suspendre(motif: 'essai widget');
    try {
      await service.updateFromReunions([]);
    } finally {
      coord.reparer(jeton);
    }
    expect(envois, isEmpty);
  });
  test(
    'L9 SQLite T0, permutation 4 et 3, auras, verrou, relecture, DQ et obsolescence',
    () async {
      sqfliteFfiInit();
      await PontElo.instance.fermer();
      PontElo.instance.utiliserFabrique(databaseFactoryFfi);
      final racine = Directory.systemTemp.createTempSync('bloc3_widget_');
      addTearDown(() async {
        await PontElo.instance.fermer();
        if (racine.existsSync()) racine.deleteSync(recursive: true);
      });
      expect(await PontElo.instance.ouvrir(racineForcee: racine.path), isTrue);
      final depot = PontElo.instance.depotPourSauvegarde!;
      final t0 = await RaccordementCycleT0(depot: depot).capturerSiAbsent(
        c,
        partantsProduits: IaPronosticEngine.analyserCourse(c),
        instantReference: maintenant,
      );
      expect(t0.issue, IssueRaccordementT0.captureEcrite);
      final cleIdentite = resoudreIdentiteT0(
        course: c,
        reunion: r,
      ).identite!.cleIdentite;
      final idPi = (await depot.requeteBruteParametree(
        'SELECT id FROM c56_pronostic_initial WHERE cle_identite = ?',
        [cleIdentite],
      ))
          .single['id'] as String;
      final classementA =
          (await ProjectionPronosticsService(depot: depot).projeter(
        cleIdentite: cleIdentite,
        nombreAffiche: 5,
      ))
              .ligneInitiale
              .classementComplet;
      final kInstantDeReference = maintenant;
      final kDepartCourse = c.instantDepartEtabli!;
      Future<void> ecrireEtatB({
        required DateTime instant,
        required Map<String, _Impose> impose,
      }) async {
        final String instantIso = instant.toUtc().toIso8601String();
        final List<Map<String, Object?>> scores = <Map<String, Object?>>[
          for (final PartantPronostic p in classementA)
            <String, Object?>{
              'numero': p.numero,
              'brut_t0': p.scoreBrut,
              'brut_t': p.scoreBrut + (impose[p.numero]?.differentiel ?? 0.0),
              'differentiel': impose[p.numero]?.differentiel ?? 0.0,
              'terme_lambda': 0.0,
              'score_s': p.scoreBrut,
              'score_normalise': p.scoreNormalise,
              'rang': impose[p.numero]?.rang ?? p.rang,
            },
        ];
        final List<String> numerosTries = <String>[
          for (final PartantPronostic p in classementA)
            if (impose.containsKey(p.numero)) p.numero,
        ]..sort();
        final Map<String, Object?> contenu = <String, Object?>{
          'version_contenu': 'act-v1',
          'cle_identite': cleIdentite,
          'id_pronostic_initial': idPi,
          'mode': 'actualisation',
          'instant_t0': kInstantDeReference.toUtc().toIso8601String(),
          'instant_reference': instantIso,
          'cible_t10': kDepartCourse
              .subtract(const Duration(minutes: 10))
              .toUtc()
              .toIso8601String(),
          'lambda': 0.0,
          'calibration_figee': 1.0,
          'normalisation_effectuee': 1,
          'ratio_norme_initial': 0.5,
          'poids_effectifs': const <String, Object?>{},
          'nombre_partants': classementA.length,
          'champ_evolue': false,
          'classement': <String>[
            for (final PartantPronostic p in (classementA.toList()
              ..sort(
                (PartantPronostic x, PartantPronostic y) =>
                    (impose[x.numero]?.rang ?? x.rang) -
                    (impose[y.numero]?.rang ?? y.rang),
              )))
              p.numero,
          ],
          'scores': scores,
          'admissibilite_r': const <String, Object?>{},
          'confiance': null,
          'libelle_rang1': null,
          'empreinte_a': 'empreinte_de_test',
        };
        final String marque = instantIso.replaceAll(RegExp(r'[^0-9]'), '');
        await depot.executerSqlParametre(
          'INSERT INTO c56_actualisation '
          '(id, id_pronostic_initial, instant_actualisation, '
          'nombre_partants_actualise, numeros_actualises, champ_evolue, '
          'contenu, version_contenu, cree_le) '
          'VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?)',
          <Object?>[
            'ac_b1_$marque',
            idPi,
            instantIso,
            classementA.length,
            jsonEncode(numerosTries),
            0,
            jsonEncode(contenu),
            'act-v1',
            instantIso,
          ],
        );
      }

      Future<void> poserVerrou() async {
        final String iso = kDepartCourse
            .subtract(const Duration(minutes: 10))
            .toUtc()
            .toIso8601String();
        await depot.executerSqlParametre(
          'INSERT INTO c56_verrou '
          '(id, id_pronostic_initial, cible_t10, instant_verrouillage, etat, '
          ' cree_le) VALUES (?, ?, ?, ?, ?, ?)',
          <Object?>[
            'vr_b1_$idPi',
            idPi,
            iso,
            iso,
            'verrouille',
            kInstantDeReference.toUtc().toIso8601String(),
          ],
        );
      }

      // ═══════════════════════════════════════════════════════════════════════

      await service.updateFromReunions([r]);
      final a = envois.single;
      expect(a['widget_cle'], cleIdentite);
      expect(a['widget_jour'], r.dateStr);
      expect(
        a['widget_ia'],
        '1@1@aucune,2@2@aucune,3@3@aucune,4@4@aucune,5@5@aucune',
      );
      expect(a['widget_pmu'], a['widget_ia']);
      expect(a['widget_b'], '0');
      expect(a['widget_verrou'], '0');
      await ecrireEtatB(
        instant: maintenant.add(const Duration(minutes: 1)),
        impose: {'3': const _Impose(4, -4.5), '4': const _Impose(3, 5.0)},
      );
      source.invalider(cleIdentite);
      await WidgetService.updateFromOpportunities([r]);
      final b = envois.last;
      expect(b['widget_ia'], a['widget_ia']);
      expect(
        b['widget_pmu'],
        '1@1@aucune,2@2@aucune,4@3@jaune,3@4@rouge,5@5@aucune',
      );
      expect(b['widget_b'], isNot('0'));
      expect(b['widget_verrou'], '0');
      await poserVerrou();
      source.invalider(cleIdentite);
      await service.updateFromReunions([r]);
      expect(envois.last['widget_verrou'], '1');
      expect(envois.last['widget_pmu'], b['widget_pmu']);
      expect((await service.lireDonneesActuelles())['course'], c.nom);
      final trace = Platform.environment['TRACE_WIDGET'];
      if (trace != null) File(trace).writeAsStringSync(jsonEncode(envois.last));
      final dq = c.copyWith(
        partants: [
          for (final p in c.partants)
            p.numero == '4' ? p.copyWith(statutPmu: 'DISQUALIFIE') : p,
        ],
      );
      await service.updateFromReunions([
        r.copyWith(courses: [dq]),
      ]);
      expect(envois.last['widget_etat'], 'hors_course');
      expect(envois.last.containsKey('widget_pmu'), isFalse);
      source.invaliderTout();
      final nb = envois.length;
      final lente = service.updateFromReunions([r]);
      await service.updateFromReunions([]);
      await lente;
      expect(envois, hasLength(nb + 1));
      expect(envois.last['widget_etat'], 'vide');
    },
  );
}
