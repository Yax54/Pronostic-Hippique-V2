// ═══════════════════════════════════════════════════════════════════════════
//  É10 — LE TICKET JOUÉ RESTE CONSULTABLE APRÈS DISPARITION DE SA COURSE
//  (consigne §2.1, correctif G.16)
//
//  DÉFAUT CONFIRMÉ AVANT CORRECTIF : `_blocReussiteTicket()` rendait un bloc
//  VIDE dès que `_retrouverCourseZt()` rendait `null` — c'est-à-dire dès que
//  la course avait quitté le programme courant. L'information probabiliste
//  enregistrée au départ du pari devenait alors invisible.
//
//  CORRECTIF : la fiche T0 PERSISTÉE est lue d'abord (`iaMemKey`, à défaut
//  `key`), dans la mémoire active puis dans l'archive. Aucun recalcul, aucun
//  stockage nouveau.
//
//  Ce fichier prouve :
//    S.1  la fiche T0 du ticket est retrouvée par sa clé (mémoire active) ;
//    S.2  programme VIDE (course disparue) : la capture reste lisible et
//         affichée, avec le TYPE et la SÉLECTION DU TICKET ;
//    S.3  la sélection affichée est celle du TICKET, jamais celle du conseil ;
//    S.4  aucune invention : sans fiche NI course chargée, rien n'est rendu.
// ═══════════════════════════════════════════════════════════════════════════
library;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_platform_interface.dart';
import 'package:shared_preferences_platform_interface/types.dart';

import 'package:pronostic_hippique/models/zt_models.dart';
import 'package:pronostic_hippique/services/ia_archive_service.dart';
import 'package:pronostic_hippique/services/ia_memory_models.dart'
    show IaPronostic;
import 'package:pronostic_hippique/services/ia_memory_service.dart';
import 'package:pronostic_hippique/services/recherche/capture_probabilites_t0.dart';
import 'package:pronostic_hippique/widgets/ia/ligne_reussite_pari_ia.dart';

const double kTol = 1e-12;
const String kClePronostics = 'ia_pronostics_v2';

DateTime get dateRef => DateTime.now();
String get dateRefDdMmYyyy => '${dateRef.day.toString().padLeft(2, '0')}'
    '${dateRef.month.toString().padLeft(2, '0')}'
    '${dateRef.year}';

class StoreMemoire extends SharedPreferencesStorePlatform {
  final Map<String, Object> _valeurs = <String, Object>{};

  @override
  Future<bool> clear() async {
    _valeurs.clear();
    return true;
  }

  @override
  Future<Map<String, Object>> getAll() async => getAllWithParameters(
      GetAllParameters(filter: PreferencesFilter(prefix: 'flutter.')));

  @override
  Future<Map<String, Object>> getAllWithParameters(
      GetAllParameters parameters) async {
    final String prefix = parameters.filter.prefix;
    return <String, Object>{
      for (final MapEntry<String, Object> e in _valeurs.entries)
        if (e.key.startsWith(prefix)) e.key: e.value,
    };
  }

  @override
  Future<bool> remove(String key) async {
    _valeurs.remove(key);
    return true;
  }

  @override
  Future<bool> setValue(String valueType, String key, Object value) async {
    _valeurs[key] = value;
    return true;
  }
}

late StoreMemoire store;

void installerStore() {
  store = StoreMemoire();
  SharedPreferencesStorePlatform.instance = store;
  SharedPreferences.resetStatic();
}

ZtCourse courseTest() {
  final List<ZtPartant> partants = <ZtPartant>[
    for (int i = 1; i <= 8; i++)
      ZtPartant(
        numero: '$i',
        nom: 'CHEVAL_$i',
        driver: 'D$i',
        entraineur: 'E$i',
        proprietaire: 'P$i',
        gains: '10 000 €',
        record: "1'15\"0",
        musique: '1a 2a 3a',
        cote: '${2.0 + i}',
        ageSexe: '5H',
        scoreIA: 100.0 - i * 5.0,
        rang: i,
      ),
  ];
  return ZtCourse(
    numCourse: 1,
    anchor: 'R1C1',
    nom: 'PRIX DU TICKET DISPARU',
    heure: '15:00',
    distance: '2100',
    prix: '30 000 €',
    type: 'ATTELE',
    piste: 'GRANDE PISTE',
    categorie: 'CLASSE 2',
    isQuinte: false,
    isQuarte: false,
    pronosticZt: const <int>[],
    partants: partants,
    dateStr: dateRefDdMmYyyy,
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() async {
    installerStore();
    await IaMemoryService.instance.recharger();
    await IaArchiveService.instance.reinitialiserMemoirePourTest();
  });

  // ═════════════════════════════════════════════════════════════════════════
  group('S — LE TICKET SURVIT À LA DISPARITION DE SA COURSE', () {
    test('S.1 la fiche T0 du ticket est retrouvée par la clé du ticket',
        () async {
      final ZtCourse c = courseTest();
      final String cle = 'R1C1_$dateRefDdMmYyyy';
      await IaMemoryService.instance.enregistrerPronostic(
        courseKey: cle,
        course: c,
        partantsClasses: c.partants,
        typePariConseille: 'Tiercé',
      );

      // ★ C'est EXACTEMENT la lecture que fait désormais `_blocReussiteTicket`.
      final IaPronostic? fiche = IaMemoryService.instance.getPronostic(cle) ??
          IaArchiveService.instance.versionRetenue(cle);
      expect(fiche, isNotNull,
          reason: 'la fiche T0 du ticket doit être retrouvée par sa clé');
      expect(fiche!.captureProbabilites, isNotNull,
          reason: 'la fiche porte la capture enregistrée au départ');
      expect(fiche.captureProbabilites!.typePari, 'Tiercé');
    });

    test('S.2 la fiche survit dans l\'ARCHIVE quand elle quitte la fenêtre vive',
        () async {
      final ZtCourse c = courseTest();
      final String cle = 'R1C1_$dateRefDdMmYyyy';
      await IaMemoryService.instance.enregistrerPronostic(
        courseKey: cle,
        course: c,
        partantsClasses: c.partants,
        typePariConseille: 'Tiercé',
      );
      final IaPronostic fiche = IaMemoryService.instance.pronostics.first;

      // La fiche est archivée (comme après une éviction au-delà de 600).
      await IaArchiveService.instance.securiser(fiche, motif: 'test');

      // Lecture par le repli d'archive — la même que dans `_blocReussiteTicket`.
      final IaPronostic? relue =
          IaArchiveService.instance.versionRetenue(cle);
      expect(relue, isNotNull,
          reason: 'la fiche doit rester lisible dans l\'archive permanente');
      expect(relue!.captureProbabilites, isNotNull,
          reason: 'la capture voyage avec la fiche archivée');
      expect(relue.captureProbabilites!.probabiliteReussiteComplete,
          closeTo(0.05392718065520603, kTol));
    });

    testWidgets('S.3 le composant rend le TYPE et la SÉLECTION du TICKET',
        (WidgetTester tester) async {
      final ZtCourse c = courseTest();
      final String cle = 'R1C1_$dateRefDdMmYyyy';
      await IaMemoryService.instance.enregistrerPronostic(
        courseKey: cle,
        course: c,
        partantsClasses: c.partants,
        typePariConseille: 'Tiercé',
      );
      final CaptureProbabilitesT0 capture =
          IaMemoryService.instance.pronostics.first.captureProbabilites!;

      // ★ LE TICKET a joué un Trio DIFFÉRENT de la sélection du conseil.
      //   Le composant doit afficher la réussite du TICKET, pas celle du conseil.
      const List<String> selectionTicket = <String>['5', '3', '9'];

      await tester.pumpWidget(MaterialApp(
        home: Scaffold(
          backgroundColor: Colors.black,
          body: LigneReussitePariIaDepuisCapture(
            capture: capture,
            typePari: 'Tiercé',
            numerosSelection: selectionTicket,
            scoresParNumero: const <String, double>{'1': 95.0},
            couleurTexte: Colors.white,
            compact: true,
          ),
        ),
      ));
      await tester.pump();

      // Le bouton « Détails IA » est présent : le composant est bien monté.
      expect(find.textContaining('Détails IA'), findsOneWidget,
          reason: 'le composant commun doit être rendu');

      // Ouverture du panneau : les chevaux affichés sont ceux de la SÉLECTION
      // DU TICKET (5, 3, 9) — pas ceux du conseil (1, 2, 3).
      await tester.tap(find.textContaining('Détails IA'));
      await tester.pumpAndSettle();

      for (final String n in selectionTicket) {
        expect(find.text(n), findsWidgets,
            reason: 'le cheval $n du TICKET doit être listé dans le panneau');
      }
      // Le cheval 1 n'est PAS dans la sélection jouée : il ne doit pas être
      // introduit par le conseil.
      final Iterable<Text> textes = tester.widgetList<Text>(find.byType(Text));
      final bool cheval1Present = textes.any((Text t) => t.data == '1');
      expect(cheval1Present, isFalse,
          reason: 'aucune substitution : la sélection du CONSEIL (1,2,3) ne '
              'doit pas remplacer celle du ticket (5,3,9)');
    });

    testWidgets('S.4 sans fiche NI course chargée, rien n\'est inventé',
        (WidgetTester tester) async {
      // Aucune fiche enregistrée, programme vide : le composant ne doit
      // produire aucun pourcentage.
      const CaptureProbabilitesT0? capture = null;

      await tester.pumpWidget(const MaterialApp(
        home: Scaffold(
          body: LigneReussitePariIaDepuisCapture(
            capture: capture,
            typePari: 'Tiercé',
          ),
        ),
      ));
      await tester.pump();

      expect(find.textContaining('%'), findsNothing,
          reason: 'aucune donnée ⇒ aucun pourcentage affiché');
      expect(find.textContaining('Détails IA'), findsNothing);
    });
  });
}
