// ═══════════════════════════════════════════════════════════════════════════
//  CHANTIER 56 — LOT 2 / ARB-46 — ADAPTATEUR D'IDENTITÉ T₀ : PREUVES
//
//  CE QUE CE FICHIER DÉMONTRE
//  --------------------------
//  • la date est convertie STRICTEMENT et validée au CALENDRIER réel
//    (bissextiles incluses), sans jamais subir la normalisation de DateTime ;
//  • aucun numéro n'est inventé, aucune date de repli, aucun DateTime.now() ;
//  • l'identité est bien celle de `cleCourseIdentite()` — comparée à l'appel
//    DIRECT de la fonction existante, pas à une valeur recopiée ;
//  • l'hippodrome ne participe pas à l'identité ;
//  • toute contradiction entre `ZtReunion` et `ZtCourse` est un REFUS motivé ;
//  • un refus ne produit aucune identité partielle.
//
//  ⚠️ ANTI-TAUTOLOGIE. Les clés attendues ne sont jamais recopiées à la main
//     depuis la sortie observée : elles sont recalculées par APPEL DIRECT de
//     `ident.cleCourseIdentite` / `ident.cleCourse`, c'est-à-dire par la même
//     fonction de production. Le test prouve donc l'ÉGALITÉ DE DEUX CHEMINS
//     VERS LA MÊME FONCTION, et non l'égalité d'une valeur avec elle-même.
// ═══════════════════════════════════════════════════════════════════════════

import 'package:flutter_test/flutter_test.dart';

import 'package:pronostic_hippique/data/connaissances/_core/identifiants.dart'
    as ident;
import 'package:pronostic_hippique/models/zt_models.dart';
import 'package:pronostic_hippique/services/adaptateur_identite_t0.dart';

ZtCourse _course({
  int numCourse = 3,
  String anchor = 'R2C3',
  String dateStr = '22112026',
  int nbPartants = 3,
}) =>
    ZtCourse(
      numCourse: numCourse,
      anchor: anchor,
      nom: 'PRIX_TEST',
      heure: '14:15',
      distance: '2700',
      prix: '50000',
      type: 'Trot Attelé',
      piste: 'Sable',
      categorie: 'D',
      isQuinte: true,
      pronosticZt: const [1, 2, 3],
      partants: List.generate(
          nbPartants,
          (i) => ZtPartant(
                numero: '${i + 1}',
                nom: 'C${i + 1}',
                driver: 'D',
                entraineur: 'E',
                proprietaire: 'P',
                gains: '1000',
                record: '1\'10"0',
                musique: '1a2a',
                cote: '4.0',
                ageSexe: '5 M',
                poids: 57.0,
                placeDepartInt: 1,
                joursRepos: 10,
                hippodromeActuel: 'VINCENNES',
                statsJockeyCsv: 'J|15|40|12',
                statsHippodromeCsv: 'V|20|45|15',
                statsEntraineurCsv: 'E|12|33|8',
                eloRating: 1500.0,
                eloNbCourses: 20,
                eloVariationMois: 5.0,
                statsTerrainCsv: 'bon|6|2|4',
                gainsDernierAn: 5000,
              )),
      dateStr: dateStr,
    );

ZtReunion _reunion({
  String code = 'R2',
  String dateStr = '22112026',
  List<ZtCourse>? courses,
}) =>
    ZtReunion(
      code: code,
      lieu: 'VINCENNES',
      discipline: 'Trot',
      dateStr: dateStr,
      courses: courses ?? <ZtCourse>[],
    );

void main() {
  // ─────────────────────────────────────────────────────────────────────────
  group('Date — conversion stricte et validité calendaire réelle', () {
    test('A1 — conversion nominale ddmmyyyy → yyyy-MM-dd', () {
      expect(dateIsoDepuisDdmmyyyy('22112026'), equals('2026-11-22'));
      expect(dateIsoDepuisDdmmyyyy('01012026'), equals('2026-01-01'));
      expect(dateIsoDepuisDdmmyyyy('31122026'), equals('2026-12-31'));
      expect(dateIsoDepuisDdmmyyyy('05062026'), equals('2026-06-05'));
    });

    test('A2 — years bissextiles : 29 février accepté SEULEMENT si réel', () {
      // 2028 est bissextile (divisible par 4, non centenaire).
      expect(dateIsoDepuisDdmmyyyy('29022028'), equals('2028-02-29'));
      // 2024 bissextile.
      expect(dateIsoDepuisDdmmyyyy('29022024'), equals('2024-02-29'));
      // 2026 ne l'est PAS : refus, PAS de report au 1er mars.
      expect(dateIsoDepuisDdmmyyyy('29022026'), isNull);
      // 2100 est séculaire non divisible par 400 : non bissextile.
      expect(dateIsoDepuisDdmmyyyy('29022100'), isNull);
      // 2000 est séculaire divisible par 400 : bissextile.
      expect(dateIsoDepuisDdmmyyyy('29022000'), equals('2000-02-29'));
    });

    test('A3 — jours et mois inexistants REFUSÉS (pas de normalisation)', () {
      // 31 novembre n'existe pas ; DateTime le transformerait en 1er décembre.
      expect(dateIsoDepuisDdmmyyyy('31112026'), isNull);
      // 30 février.
      expect(dateIsoDepuisDdmmyyyy('30022026'), isNull);
      // 31 avril.
      expect(dateIsoDepuisDdmmyyyy('31042026'), isNull);
      // mois 13, jour 00, mois 00.
      expect(dateIsoDepuisDdmmyyyy('01132026'), isNull);
      expect(dateIsoDepuisDdmmyyyy('00122026'), isNull);
      expect(dateIsoDepuisDdmmyyyy('01002026'), isNull);
    });

    test('A4 — formats non conformes REFUSÉS', () {
      expect(dateIsoDepuisDdmmyyyy(null), isNull);
      expect(dateIsoDepuisDdmmyyyy(''), isNull);
      expect(dateIsoDepuisDdmmyyyy('2211202'), isNull); // 7 chiffres
      expect(dateIsoDepuisDdmmyyyy('221120266'), isNull); // 9 chiffres
      expect(dateIsoDepuisDdmmyyyy('22/11/26'), isNull);
      expect(dateIsoDepuisDdmmyyyy('2026-11-22'), isNull); // ISO refusé
      expect(dateIsoDepuisDdmmyyyy('2211 2026'), isNull);
      expect(dateIsoDepuisDdmmyyyy('22112O26'), isNull); // lettre O
    });

    test('A5 — trim périphérique autorisé, rien d\'autre', () {
      expect(dateIsoDepuisDdmmyyyy('  22112026  '), equals('2026-11-22'));
      expect(dateIsoDepuisDdmmyyyy('\t22112026\n'), equals('2026-11-22'));
    });
  });

  // ─────────────────────────────────────────────────────────────────────────
  group('Numéros — lecture stricte, aucune invention', () {
    test('B1 — ancre R{n}C{n} lue correctement', () {
      expect(numerosDepuisAnchor('R2C3'), equals((reunion: 2, course: 3)));
      expect(numerosDepuisAnchor('R12C7'), equals((reunion: 12, course: 7)));
      expect(
          numerosDepuisAnchor('  R5C12  '), equals((reunion: 5, course: 12)));
    });

    test('B2 — ancres illisibles REFUSÉES', () {
      // ⚠️ `R2C0` et `R0C3` ne sont PAS ici : ce sont des ancres LISIBLES qui
      //    portent un numéro nul. Elles doivent être lues, puis REFUSÉES par la
      //    validation avec le motif `numero_non_positif` — le test D6 le
      //    vérifie. Les rejeter dès la lecture produirait un diagnostic
      //    trompeur (« ancre illisible ») au lieu du motif exact.
      for (final a in <String?>[
        null,
        '',
        'C3',
        'R2',
        'R2C',
        'r2c3',
        'R2C3X',
        'R-1C3',
        'R2 C3',
        'R2C3_22112026',
        'RR2C3',
      ]) {
        expect(numerosDepuisAnchor(a), isNull, reason: 'ancre « $a »');
      }
    });

    test('B2bis — une ancre lisible à numéro nul est LUE (0), pas illisible',
        () {
      expect(numerosDepuisAnchor('R2C0'), equals((reunion: 2, course: 0)));
      expect(numerosDepuisAnchor('R0C3'), equals((reunion: 0, course: 3)));
    });

    test('B3 — code de réunion R{n} lu, le reste refusé', () {
      expect(numeroDepuisCodeReunion('R3'), equals(3));
      expect(numeroDepuisCodeReunion(' R12 '), equals(12));
      // `R0` est LISIBLE (0) : le refus vient de la validation, motif exact.
      expect(numeroDepuisCodeReunion('R0'), equals(0));
      for (final c in <String?>[null, '', 'R', 'R-2', 'R3C4', 'r3', '3']) {
        expect(numeroDepuisCodeReunion(c), isNull, reason: 'code « $c »');
      }
    });
  });

  // ─────────────────────────────────────────────────────────────────────────
  group('Résolution — cas nominaux, égalité avec les fonctions existantes', () {
    test('C1 — ZtCourse seul : identité ÉGALE à cleCourseIdentite()', () {
      final c = _course();
      final res = resoudreIdentiteT0(course: c);
      expect(res.resolu, isTrue, reason: res.diagnosticRefus ?? '');

      // Recalcul INDÉPENDANT par appel direct de la fonction de production.
      final attendu = ident.cleCourseIdentite(
        dateCourse: '2026-11-22',
        reunion: 2,
        course: 3,
      );
      expect(res.identite!.cleIdentite, equals(attendu));
      expect(res.identite!.dateIso, equals('2026-11-22'));
      expect(res.identite!.reunion, equals(2));
      expect(res.identite!.course, equals(3));
    });

    test('C2 — ZtReunion fourni : même identité, contexte authentique', () {
      final c = _course();
      final r = _reunion(code: 'R2', dateStr: '22112026', courses: [c]);
      final viaReunion = resoudreIdentiteT0(course: c, reunion: r);
      final viaCourse = resoudreIdentiteT0(course: c);
      expect(viaReunion.resolu, isTrue);
      expect(viaReunion.identite!.cleIdentite,
          equals(viaCourse.identite!.cleIdentite),
          reason: 'Les deux contextes décrivent la MÊME course : ils doivent '
              'produire la MÊME identité.');
    });

    test('C3 — l\'hippodrome ne participe PAS à l\'identité', () {
      final a = _course(anchor: 'R2C3', dateStr: '22112026');
      // Deux courses identiques hormis l'hippodrome des partants.
      final b = ZtCourse(
        numCourse: 3,
        anchor: 'R2C3',
        nom: 'AUTRE_NOM', // attribut différent
        heure: '16:30',
        distance: '3000',
        prix: '99000',
        type: 'Plat',
        piste: 'Gazon',
        categorie: 'A',
        isQuinte: false,
        pronosticZt: const <int>[],
        partants: const <ZtPartant>[],
        dateStr: '22112026',
      );
      final ra = resoudreIdentiteT0(course: a);
      final rb = resoudreIdentiteT0(course: b);
      expect(ra.identite!.cleIdentite, equals(rb.identite!.cleIdentite),
          reason: 'Nom, heure, distance, prix, type, piste, catégorie sont des '
              'ATTRIBUTS : ils ne changent pas l\'identité §4.');
      // La clé technique, elle, est aussi sans hippodrome → identique.
      final attenduCo =
          ident.cleCourse(dateCourse: '2026-11-22', reunion: 2, course: 3);
      expect(ra.identite!.cleCourse, equals(attenduCo));
    });

    test('C4 — la clé technique diffère de la clé d\'identité', () {
      final res = resoudreIdentiteT0(course: _course());
      expect(res.identite!.cleIdentite.startsWith('ci_'), isTrue);
      expect(res.identite!.cleCourse.startsWith('co_'), isTrue);
      expect(res.identite!.cleIdentite, isNot(equals(res.identite!.cleCourse)));
    });

    // ★ C5 — RÉTABLI : distinctivité des identités (ARB-48).
    //
    // Ce contrat était porté par `L2-2.6.j` (« plusieurs réunions/courses,
    // même convention ») dans `l2_e2_instantane_t0_test.dart` jusqu'au commit
    // 306b8cf. Il a été RETIRÉ en 419a643 avec les quatre autres tests
    // `L2-2.6.i`–`.m`, en même temps que la suppression de la 3e convention
    // d'identité propre au modèle (passage à l'adaptateur unique).
    //
    // Quatre de ces cinq contrats sont couverts dans le présent fichier :
    //   · ancre inexploitable      → B2 / D4 (refus, jamais « R1 » par défaut)
    //   · date absente ou mal formée → D2 / D3 (motifs distincts)
    //   · trim des espaces          → A5 / B1 (`'  R5C12  '`)
    //   · cas nominal + convention  → C1 / C2 / C3
    // Un seul ne l'était pas : la DISTINCTIVITÉ. C1–C4 ne comparent que des
    // identités qui doivent être ÉGALES, ou deux clés de MÊME course
    // (identité vs technique). Rien ne mesurait que deux courses DIFFÉRENTES
    // produisent deux identités DIFFÉRENTES — c'est-à-dire qu'aucune
    // projection ne peut faire collisionner deux courses réelles.
    //
    // ⚠️ Ce test ne rétablit AUCUN `scoreNormaliseClampe` : il ne restaure
    // pas un compteur, il restaure une garantie mesurable.
    test('C5 — des courses DIFFÉRENTES produisent des identités DIFFÉRENTES',
        () {
      // Le cas historique de L2-2.6.j, porté sur l'identité canonique.
      final cas = <List<Object>>[
        <Object>['R1C1', 1, '01012026', '2026-01-01'],
        <Object>['R5C12', 12, '31122026', '2026-12-31'],
        <Object>['R12C7', 7, '05062026', '2026-06-05'],
      ];

      final clesIdentite = <String>{};
      final clesTechniques = <String>{};

      for (final c in cas) {
        final course = _course(
          anchor: c[0] as String,
          numCourse: c[1] as int,
          dateStr: c[2] as String,
        );
        final res = resoudreIdentiteT0(course: course);
        expect(res.resolu, isTrue, reason: res.diagnosticRefus ?? '');

        // Colonne 4 : la date ISO attendue, recalculée indépendamment.
        expect(res.identite!.dateIso, equals(c[3] as String));

        // Égalité avec la fonction de production (aucune convention propre).
        expect(
          res.identite!.cleIdentite,
          equals(ident.cleCourseIdentite(
            dateCourse: c[3] as String,
            reunion: int.parse((c[0] as String).split('C').first.substring(1)),
            course: c[1] as int,
          )),
        );

        clesIdentite.add(res.identite!.cleIdentite);
        clesTechniques.add(res.identite!.cleCourse);
      }

      // Le cœur du contrat : trois courses distinctes ⇒ trois identités
      // distinctes. Une collision ici signifierait que deux courses réelles
      // partagent la même référence T₀ — défaut d'intégrité majeur.
      expect(clesIdentite.length, equals(cas.length),
          reason: 'Deux courses distinctes ne peuvent pas partager une '
              'identité : la référence T₀ serait ambiguë.');
      expect(clesTechniques.length, equals(cas.length),
          reason: 'Même exigence sur la clé technique.');

      // Contre-épreuve : changer UN SEUL des trois numéros suffit à changer
      // l'identité — la clé n'est donc pas constante.
      final base = resoudreIdentiteT0(
          course: _course(anchor: 'R2C3', numCourse: 3, dateStr: '22112026'));
      final autreReunion = resoudreIdentiteT0(
          course: _course(anchor: 'R3C3', numCourse: 3, dateStr: '22112026'));
      final autreCourse = resoudreIdentiteT0(
          course: _course(anchor: 'R2C4', numCourse: 4, dateStr: '22112026'));
      final autreDate = resoudreIdentiteT0(
          course: _course(anchor: 'R2C3', numCourse: 3, dateStr: '23112026'));

      expect(base.identite!.cleIdentite,
          isNot(equals(autreReunion.identite!.cleIdentite)),
          reason: 'La RÉUNION participe à l\'identité.');
      expect(base.identite!.cleIdentite,
          isNot(equals(autreCourse.identite!.cleIdentite)),
          reason: 'Le NUMÉRO DE COURSE participe à l\'identité.');
      expect(base.identite!.cleIdentite,
          isNot(equals(autreDate.identite!.cleIdentite)),
          reason: 'La DATE participe à l\'identité.');
    });
  });

  // ─────────────────────────────────────────────────────────────────────────
  group('Résolution — REFUS : aucun numéro, aucune date inventés', () {
    test('D1 — aucune source', () {
      final res = resoudreIdentiteT0();
      expect(res.resolu, isFalse);
      expect(res.motifRefus, equals(kRefusAucuneSource));
    });

    test('D2 — date absente', () {
      final res = resoudreIdentiteT0(course: _course(dateStr: ''));
      expect(res.resolu, isFalse);
      expect(res.motifRefus, equals(kRefusDateAbsente));
      expect(res.identite, isNull);
    });

    test('D3 — date mal formée et date non calendaire distinguées', () {
      expect(resoudreIdentiteT0(course: _course(dateStr: '2211202')).motifRefus,
          equals(kRefusDateFormatInvalide));
      expect(
          resoudreIdentiteT0(course: _course(dateStr: '31112026')).motifRefus,
          equals(kRefusDateNonCalendaire));
      expect(
          resoudreIdentiteT0(course: _course(dateStr: '29022026')).motifRefus,
          equals(kRefusDateNonCalendaire));
    });

    test('D4 — ancre illisible → refus, jamais « R1 » par défaut', () {
      for (final a in <String>['', 'C3', 'R2', 'r2c3', 'X']) {
        final res = resoudreIdentiteT0(course: _course(anchor: a));
        expect(res.resolu, isFalse, reason: 'ancre « $a »');
        expect(res.identite, isNull);
      }
    });

    test('D5 — numCourse incohérent avec l\'ancre → refus explicite', () {
      // anchor porte C5, numCourse vaut 3.
      final res =
          resoudreIdentiteT0(course: _course(anchor: 'R2C5', numCourse: 3));
      expect(res.resolu, isFalse);
      expect(res.motifRefus, equals(kRefusAncreIncoherente));
      expect(res.diagnosticRefus, contains('C5'));
    });

    test('D6 — numéros non strictement positifs REFUSÉS', () {
      expect(resoudreIdentiteT0(course: _course(anchor: 'R0C3')).motifRefus,
          equals(kRefusNumeroNonPositif));
      expect(
          resoudreIdentiteT0(course: _course(anchor: 'R2C0', numCourse: 0))
              .motifRefus,
          equals(kRefusNumeroNonPositif));
      expect(
          resoudreIdentiteT0(course: _course(anchor: 'R2C3', numCourse: 0))
              .motifRefus,
          equals(kRefusNumeroNonPositif));
      expect(
          resoudreIdentiteT0(course: _course(anchor: 'R2C3', numCourse: -7))
              .motifRefus,
          equals(kRefusNumeroNonPositif));
    });

    test('D7 — ZtReunion avec code illisible → refus', () {
      final res =
          resoudreIdentiteT0(course: _course(), reunion: _reunion(code: 'X'));
      expect(res.resolu, isFalse);
      expect(res.motifRefus, equals(kRefusReunionAbsente));
    });

    test('D8 — contradiction de DATE entre ZtReunion et ZtCourse', () {
      final res = resoudreIdentiteT0(
        course: _course(dateStr: '22112026'),
        reunion: _reunion(dateStr: '23112026'),
      );
      expect(res.resolu, isFalse);
      expect(res.motifRefus, equals(kRefusContradictionReunionCourse));
      expect(res.identite, isNull);
    });

    test('D9 — contradiction de RÉUNION/COURSE via l\'ancre', () {
      // ZtReunion dit R5, l'ancre dit R2C3.
      final res = resoudreIdentiteT0(
        course: _course(anchor: 'R2C3', numCourse: 3),
        reunion: _reunion(code: 'R5'),
      );
      expect(res.resolu, isFalse);
      expect(res.motifRefus, equals(kRefusContradictionReunionCourse));
    });

    test('D10 — ZtReunion fourni + ancre illisible → refus, pas d\'arbitrage',
        () {
      final res = resoudreIdentiteT0(
        course: _course(anchor: 'ZZZ', numCourse: 3),
        reunion: _reunion(code: 'R2'),
      );
      expect(res.resolu, isFalse);
      expect(res.motifRefus, equals(kRefusAncreIllisible),
          reason: 'La cohérence ne peut pas être vérifiée : on refuse plutôt '
              'que de choisir silencieusement la source ZtReunion.');
    });

    test('D11 — ZtReunion seul, sans ZtCourse → refus (course inconnue)', () {
      final res = resoudreIdentiteT0(reunion: _reunion());
      expect(res.resolu, isFalse);
      expect(res.motifRefus, equals(kRefusCourseAbsente),
          reason: 'ZtReunion ne porte pas de numéro de course : on ne peut pas '
              'le déduire sans inventer.');
    });

    test('D12 — aucun refus ne laisse d\'identité partielle', () {
      final cas = <ResolutionIdentiteT0>[
        resoudreIdentiteT0(),
        resoudreIdentiteT0(course: _course(dateStr: '')),
        resoudreIdentiteT0(course: _course(anchor: 'X')),
        resoudreIdentiteT0(course: _course(anchor: 'R2C5', numCourse: 3)),
        resoudreIdentiteT0(
            course: _course(), reunion: _reunion(dateStr: '01012027')),
      ];
      for (final r in cas) {
        expect(r.resolu, isFalse);
        expect(r.identite, isNull);
        expect(r.motifRefus, isNotNull);
        expect(r.diagnosticRefus, isNotNull);
        expect(r.diagnosticRefus!.isNotEmpty, isTrue);
      }
    });
  });

  // ─────────────────────────────────────────────────────────────────────────
  group('Déterminisme et absence d\'horloge', () {
    test('E1 — deux résolutions successives donnent la même identité', () {
      final a = resoudreIdentiteT0(course: _course());
      final b = resoudreIdentiteT0(course: _course());
      expect(a.identite!.cleIdentite, equals(b.identite!.cleIdentite));
      expect(a.identite!.dateIso, equals(b.identite!.dateIso));
    });

    test('E2 — une ancre valide SANS date ne produit jamais la date du jour',
        () {
      // Si un repli sur l'horloge existait, cette résolution réussirait avec
      // la date d'aujourd'hui. Elle doit ÉCHOUER.
      final res = resoudreIdentiteT0(course: _course(dateStr: ''));
      expect(res.resolu, isFalse);
      expect(res.motifRefus, equals(kRefusDateAbsente));
      final aujourdhui = DateTime.now();
      final iso =
          '${aujourdhui.year}-${aujourdhui.month.toString().padLeft(2, '0')}'
          '-${aujourdhui.day.toString().padLeft(2, '0')}';
      expect(res.diagnosticRefus, isNot(contains(iso)),
          reason: 'Aucune date du jour ne doit apparaître dans le diagnostic.');
    });
  });
}
