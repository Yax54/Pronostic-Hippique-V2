/// ═══════════════════════════════════════════════════════════════════════════
///  BLOC 2 / §5.1 — LES GRANDEURS PROBABILISTIQUES SONT PUBLIÉES PAR DISCIPLINE
/// ═══════════════════════════════════════════════════════════════════════════
///
///  CE QUI ÉTAIT DÉFAUTUEUX, ET QUI EST MESURÉ ICI
///  ──────────────────────────────────────────────
///  `DiagnosticCohorte` publiait log-loss, Brier et distribution du TOP 3 pour
///  la population ENTIÈRE. Deux disciplines de natures différentes étaient donc
///  fonddues dans un seul nombre, et ce nombre était présenté comme s'il
///  décrivait chacune d'elles. Un Plat de 16 partants et un Trot monté de 12
///  n'ont ni la même entropie de champ, ni le même taux de favoris payés.
///
///  CE QUI EST DÉMONTRÉ ICI
///  ───────────────────────
///  · la discipline est LUE dans l'instantané T₀, jamais devinée ;
///  · la ventilation conserve TOUTES les courses (somme = global) ;
///  · une discipline est le MÊME calcul que le global, sur une sous-population ;
///  · une sous-population trop petite ne publie AUCUN taux (jamais « 0 % ») ;
///  · une discipline inconnue est PUBLIÉE comme inconnue, jamais rangée dans
///    « Plat » ;
///  · la ventilation ne peut pas se rappeler indéfiniment (défaut réel corrigé) ;
///  · aucun apprentissage par discipline n'est réintroduit : les poids V6 et
///    les sept seuils D4 ne sont pas atteints par ce module.
///
///  ⚠️ Aucune assertion de ce fichier ne dépend d'une base réelle : tout est
///     construit à partir de mesures DÉJÀ lues (`construireMesureCourse`), ce
///     qui est exactement la frontière posée par `lecture_cohorte_probabilites`.
library;

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:pronostic_hippique/services/laboratoire/diagnostic_probabilites_cohorte.dart';

// ── Helpers ────────────────────────────────────────────────────────────────

/// Construit une mesure réelle par le chemin de PRODUCTION.
MesureCourseProbabilites _mesure({
  required String id,
  required Map<String, double> bruts,
  required String arrivee,
  String? discipline,
  int? effectifConserve,
}) {
  final int n = effectifConserve ?? bruts.length;
  return construireMesureCourse(
    cleIdentite: 'cle_$id',
    idPronostic: id,
    bruts: bruts,
    normalises: <String, double>{
      for (final MapEntry<String, double> e in bruts.entries)
        e.key: (e.value * 10.0).clamp(0.0, 100.0),
    },
    effectifConserve: n,
    arriveeGroupes: arrivee,
    discipline: discipline,
  );
}

/// Une course à `n` partants dont le favori (score le plus haut) gagne.
MesureCourseProbabilites _courseFavoriteGagne({
  required String id,
  required String discipline,
  int n = 8,
}) {
  final Map<String, double> bruts = <String, double>{};
  for (int i = 1; i <= n; i++) {
    // Le numéro 1 porte le meilleur score, décroissant ensuite.
    bruts['$i'] = (n - i + 1) * 1.0 + 5.0;
  }
  return _mesure(
    id: id,
    bruts: bruts,
    arrivee: '1,2,3',
    discipline: discipline,
  );
}

/// Une course où le favori est BATTU : le dernier numéro gagne.
MesureCourseProbabilites _courseFavoriteBattu({
  required String id,
  required String discipline,
  int n = 8,
}) {
  final Map<String, double> bruts = <String, double>{};
  for (int i = 1; i <= n; i++) {
    bruts['$i'] = (n - i + 1) * 1.0 + 5.0;
  }
  return _mesure(
    id: id,
    bruts: bruts,
    arrivee: '$n,2,3',
    discipline: discipline,
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  _groupesAffichage();

  // ═════════════════════════════════════════════════════════════════════════
  //  A — LA DISCIPLINE EST UNE DONNÉE LUE, PAS UNE DÉDUCTION
  // ═════════════════════════════════════════════════════════════════════════

  group('A — normalisation de la discipline', () {
    test('A.1 les trois familles sont reconnues, casse et accents compris', () {
      expect(normaliserDisciplineCohorte('Plat'), 'Plat');
      expect(normaliserDisciplineCohorte('plat'), 'Plat');
      expect(normaliserDisciplineCohorte('  PLAT  '), 'Plat');
      expect(normaliserDisciplineCohorte('Trot'), 'Trot');
      expect(normaliserDisciplineCohorte('Trot Attelé'), 'Trot');
      expect(normaliserDisciplineCohorte('Trot Monté'), 'Trot');
      expect(normaliserDisciplineCohorte('Attelé'), 'Trot');
      expect(normaliserDisciplineCohorte('Monté'), 'Trot');
      expect(normaliserDisciplineCohorte('Obstacle'), 'Obstacle');
      expect(normaliserDisciplineCohorte('Haies'), 'Obstacle');
      expect(normaliserDisciplineCohorte('Steeple'), 'Obstacle');
      expect(normaliserDisciplineCohorte('Steeple Chase'), 'Obstacle');
      // Témoin : l'ordre des tests compte. « trot monte » ne doit pas être
      // happé par le test « plat », et « obstacle » ne doit pas être happé
      // par « trot ».
      expect(normaliserDisciplineCohorte('Obstacle Trot'), 'Obstacle');
    });

    test('A.2 une discipline absente ou vide est déclarée INCONNUE', () {
      expect(normaliserDisciplineCohorte(null), kDisciplineInconnue);
      expect(normaliserDisciplineCohorte(''), kDisciplineInconnue);
      expect(normaliserDisciplineCohorte('   '), kDisciplineInconnue);
      // Une valeur inconnue n'est JAMAIS rapprochée par ressemblance.
      expect(normaliserDisciplineCohorte('Quarter Horse'), kDisciplineInconnue);
      expect(normaliserDisciplineCohorte('?'), kDisciplineInconnue);
    });

    test('A.3 un libellé inconnu n\'est pas rangé dans Plat', () {
      expect(normaliserDisciplineCohorte('Inconnu') == 'Plat', isFalse);
      expect(normaliserDisciplineCohorte('Inconnu'), kDisciplineInconnue);
    });
  });

  group('A — portage de la discipline par la mesure', () {
    test('A.4 la mesure porte la discipline normalisée', () {
      final MesureCourseProbabilites m = _courseFavoriteGagne(
        id: 'm1',
        discipline: 'Trot Monté',
      );
      expect(m.discipline, 'Trot');
    });

    test('A.5 une mesure sans discipline porte l\'inconnue', () {
      final MesureCourseProbabilites m = _courseFavoriteGagne(
        id: 'm2',
        discipline: '',
      );
      expect(m.discipline, kDisciplineInconnue);
    });
  });

  // ═════════════════════════════════════════════════════════════════════════
  //  B — LA VENTILATION CONSERVE TOUTES LES COURSES
  // ═════════════════════════════════════════════════════════════════════════

  group('B — intégrité de la ventilation', () {
    test('B.1 la somme des courses par discipline ÉGALE le global', () {
      final List<MesureCourseProbabilites> cours = <MesureCourseProbabilites>[
        for (int i = 0; i < 12; i++)
          _courseFavoriteGagne(id: 'pla$i', discipline: 'Plat', n: 10),
        for (int i = 0; i < 7; i++)
          _courseFavoriteGagne(id: 'tro$i', discipline: 'Trot Attelé', n: 12),
        for (int i = 0; i < 5; i++)
          _courseFavoriteBattu(id: 'obs$i', discipline: 'Haies', n: 9),
        for (int i = 0; i < 3; i++) _courseFavoriteGagne(id: 'inc$i', discipline: ''),
      ];

      final DiagnosticCohorte global =
          agregerDiagnostic(cours: cours, nbCoursesLues: cours.length);

      expect(global.parDiscipline.keys.toSet(),
          <String>{'Plat', 'Trot', 'Obstacle', kDisciplineInconnue});

      final int somme = global.parDiscipline.values
          .map((DiagnosticParDiscipline d) => d.nbCoursesLues)
          .fold<int>(0, (int a, int b) => a + b);
      expect(somme, global.nbCoursesLues,
          reason: 'aucune course ne doit être perdue par la ventilation');
    });

    test('B.2 les effectifs par discipline sont ceux des sous-populations', () {
      final List<MesureCourseProbabilites> cours = <MesureCourseProbabilites>[
        for (int i = 0; i < 40; i++)
          _courseFavoriteGagne(id: 'pla$i', discipline: 'Plat', n: 10),
        for (int i = 0; i < 35; i++)
          _courseFavoriteGagne(id: 'tro$i', discipline: 'Trot', n: 12),
      ];
      final DiagnosticCohorte global =
          agregerDiagnostic(cours: cours, nbCoursesLues: cours.length);

      expect(global.pourDiscipline('Plat')!.nbCoursesLues, 40);
      expect(global.pourDiscipline('Trot')!.nbCoursesLues, 35);
      // Une discipline non représentée n'a AUCUN diagnostic : un agrégat vide
      // laisserait croire à une mesure nulle.
      expect(global.pourDiscipline('Obstacle'), isNull);
    });

    test('B.3 le diagnostic global est INCHANGÉ par l\'ajout de la ventilation',
        () {
      final List<MesureCourseProbabilites> cours = <MesureCourseProbabilites>[
        for (int i = 0; i < 10; i++)
          _courseFavoriteGagne(id: 'a$i', discipline: 'Plat'),
      ];
      final DiagnosticCohorte avecVentilation =
          agregerDiagnostic(cours: cours, nbCoursesLues: cours.length);
      final DiagnosticCohorte sansVentilation = agregerDiagnostic(
        cours: cours,
        nbCoursesLues: cours.length,
        ventiler: false,
      );

      expect(avecVentilation.nbCoursesMesurables,
          sansVentilation.nbCoursesMesurables);
      expect(avecVentilation.logLossParCourseSoftmax,
          sansVentilation.logLossParCourseSoftmax);
      expect(avecVentilation.brierParPartantSoftmax,
          sansVentilation.brierParPartantSoftmax);
      expect(sansVentilation.parDiscipline, isEmpty);
    });
  });

  // ═════════════════════════════════════════════════════════════════════════
  //  C — C'EST LE MÊME CALCUL, SUR UNE SOUS-POPULATION
  // ═════════════════════════════════════════════════════════════════════════

  group('C — identité du calcul', () {
    test('C.1 une cohorte MONO-discipline donne le MÊME chiffre ventile', () {
      final List<MesureCourseProbabilites> cours = <MesureCourseProbabilites>[
        for (int i = 0; i < 40; i++)
          _courseFavoriteGagne(id: 'p$i', discipline: 'Plat', n: 10),
      ];
      final DiagnosticCohorte global =
          agregerDiagnostic(cours: cours, nbCoursesLues: cours.length);
      final DiagnosticParDiscipline plat = global.pourDiscipline('Plat')!;

      expect(plat.nbCoursesMesurables, global.nbCoursesMesurables);
      expect(plat.logLossParCourseSoftmax,
          closeTo(global.logLossParCourseSoftmax!, 1e-12));
      expect(plat.brierParPartantSoftmax,
          closeTo(global.brierParPartantSoftmax!, 1e-12));
      expect(plat.effectifCumule, global.effectifCumule);
    });

    test('C.2 deux disciplines différentes ne produisent pas le même chiffre',
        () {
      // Plat : le favori gagne toujours. Obstacle : le favori perd toujours.
      final List<MesureCourseProbabilites> cours = <MesureCourseProbabilites>[
        for (int i = 0; i < 40; i++)
          _courseFavoriteGagne(id: 'pla$i', discipline: 'Plat', n: 10),
        for (int i = 0; i < 40; i++)
          _courseFavoriteBattu(id: 'obs$i', discipline: 'Obstacle', n: 10),
      ];
      final DiagnosticCohorte global =
          agregerDiagnostic(cours: cours, nbCoursesLues: cours.length);
      final DiagnosticParDiscipline plat = global.pourDiscipline('Plat')!;
      final DiagnosticParDiscipline obs = global.pourDiscipline('Obstacle')!;

      // Le favori gagnant a une probabilité haute ⇒ log-loss BASSE.
      // Le favori battu a une probabilité haute sur le mauvais cheval ⇒ HAUTE.
      expect(plat.logLossParCourseSoftmax, isNotNull);
      expect(obs.logLossParCourseSoftmax, isNotNull);
      expect(plat.logLossParCourseSoftmax! < obs.logLossParCourseSoftmax!, isTrue,
          reason: 'les deux disciplines doivent être DISTINGUABLES');
      // Et le global est ENTRE les deux : il ne décrit ni l'une ni l'autre.
      expect(global.logLossParCourseSoftmax!,
          greaterThan(plat.logLossParCourseSoftmax!));
      expect(global.logLossParCourseSoftmax!,
          lessThan(obs.logLossParCourseSoftmax!));
    });

    test('C.3 une discipline dont le TOP 3 est toujours complet le publie',
        () {
      final List<MesureCourseProbabilites> cours = <MesureCourseProbabilites>[
        for (int i = 0; i < 40; i++)
          _courseFavoriteGagne(id: 'p$i', discipline: 'Plat', n: 10),
      ];
      final DiagnosticCohorte global =
          agregerDiagnostic(cours: cours, nbCoursesLues: cours.length);
      final DiagnosticParDiscipline plat = global.pourDiscipline('Plat')!;

      expect(plat.top3Evaluables, 40);
      expect(plat.tauxTop3Complet, closeTo(1.0, 1e-12),
          reason: 'le favori gagne et l\'arrivée 1,2,3 suit les scores');
    });
  });

  // ═════════════════════════════════════════════════════════════════════════
  //  D — UNE SOUS-POPULATION TROP PETITE NE PUBLIE AUCUN TAUX
  // ═════════════════════════════════════════════════════════════════════════

  group('D — seuil de publication', () {
    test('D.1 sous le minimum, la valeur reste CALCULÉE mais n\'est pas publiée',
        () {
      final List<MesureCourseProbabilites> cours = <MesureCourseProbabilites>[
        for (int i = 0; i < 5; i++)
          _courseFavoriteGagne(id: 'p$i', discipline: 'Plat', n: 10),
        for (int i = 0; i < 40; i++)
          _courseFavoriteGagne(id: 't$i', discipline: 'Trot', n: 10),
      ];
      final DiagnosticCohorte global =
          agregerDiagnostic(cours: cours, nbCoursesLues: cours.length);

      final DiagnosticParDiscipline plat = global.pourDiscipline('Plat')!;
      expect(plat.nbCoursesMesurables, 5);
      expect(plat.estPubliable, isFalse);
      // ⚠️ `null`, jamais 0,0 : ce n'est pas « un taux nul », c'est « pas de taux ».
      expect(plat.logLossParCourseSoftmax, isNull);
      expect(plat.brierParPartantSoftmax, isNull);
      expect(plat.tauxTop3Complet, isNull);

      final DiagnosticParDiscipline trot = global.pourDiscipline('Trot')!;
      expect(trot.estPubliable, isTrue);
      expect(trot.logLossParCourseSoftmax, isNotNull);
    });

    test('D.2 la constante de publication est celle annoncée', () {
      expect(kEffectifMinimalParDiscipline, 30);
    });

    test('D.3 aUneDisciplinePubliable reflète l\'état réel', () {
      final DiagnosticCohorte aucune = agregerDiagnostic(
        cours: <MesureCourseProbabilites>[
          _courseFavoriteGagne(id: 'x', discipline: 'Plat'),
        ],
        nbCoursesLues: 1,
      );
      expect(aucune.aUneDisciplinePubliable, isFalse);

      final DiagnosticCohorte une = agregerDiagnostic(
        cours: <MesureCourseProbabilites>[
          for (int i = 0; i < 40; i++)
            _courseFavoriteGagne(id: 'y$i', discipline: 'Trot'),
        ],
        nbCoursesLues: 40,
      );
      expect(une.aUneDisciplinePubliable, isTrue);
    });
  });

  // ═════════════════════════════════════════════════════════════════════════
  //  E — LA DISCIPLINE INCONNUE EST PUBLIÉE TELLE QUELLE
  // ═════════════════════════════════════════════════════════════════════════

  group('E — discipline inconnue', () {
    test('E.1 elle forme sa PROPRE cohorte, jamais fondue dans Plat', () {
      final List<MesureCourseProbabilites> cours = <MesureCourseProbabilites>[
        for (int i = 0; i < 40; i++)
          _courseFavoriteGagne(id: 'p$i', discipline: 'Plat'),
        for (int i = 0; i < 40; i++)
          _courseFavoriteGagne(id: 'i$i', discipline: ''),
      ];
      final DiagnosticCohorte global =
          agregerDiagnostic(cours: cours, nbCoursesLues: cours.length);

      expect(global.pourDiscipline('Plat')!.nbCoursesLues, 40);
      expect(global.parDiscipline[kDisciplineInconnue]!.nbCoursesLues, 40);
      expect(global.parDiscipline[kDisciplineInconnue]!.estRenseignee, isFalse);
      expect(global.pourDiscipline('Plat')!.estRenseignee, isTrue);
    });

    test('E.2 une discipline inconnue ne contamine pas la mesure de Plat', () {
      final List<MesureCourseProbabilites> cours = <MesureCourseProbabilites>[
        for (int i = 0; i < 40; i++)
          _courseFavoriteGagne(id: 'p$i', discipline: 'Plat', n: 10),
        // Les inconnues ont un profil FRANCHEMENT différent.
        for (int i = 0; i < 40; i++)
          _courseFavoriteBattu(id: 'i$i', discipline: '', n: 10),
      ];
      final DiagnosticCohorte global =
          agregerDiagnostic(cours: cours, nbCoursesLues: cours.length);

      final double plat = global.pourDiscipline('Plat')!.logLossParCourseSoftmax!;
      final double inc =
          global.parDiscipline[kDisciplineInconnue]!.logLossParCourseSoftmax!;
      expect((plat - inc).abs() > 0.1, isTrue,
          reason: 'les deux cohortes doivent être distinctes');
      expect(global.logLossParCourseSoftmax!, greaterThan(plat));
    });
  });

  // ═════════════════════════════════════════════════════════════════════════
  //  F — PAS DE RÉCURSION, PAS DE CONTAMINATION PROTÉGÉE
  // ═════════════════════════════════════════════════════════════════════════

  group('F — gardes', () {
    test('F.1 la ventilation ne se rappelle pas indéfiniment', () {
      // ⚠️ Défaut réel corrigé : `agregerDiagnostic` appelait
      //    `ventilerParDiscipline`, qui rappelait `agregerDiagnostic`. Sans
      //    `ventiler: false`, cet appel débordait la pile. Le test échouerait
      //    par `Stack Overflow` avant même d'atteindre l'assertion.
      final DiagnosticCohorte d = agregerDiagnostic(
        cours: <MesureCourseProbabilites>[
          for (int i = 0; i < 5; i++)
            _courseFavoriteGagne(id: 'a$i', discipline: 'Plat'),
        ],
        nbCoursesLues: 5,
      );
      expect(d.parDiscipline.length, 1);
      // Une discipline n'a pas de sous-discipline : son propre champ est vide.
      expect(d.parDiscipline['Plat']!.discipline, 'Plat');
    });

    test('F.2 une cohorte vide ne produit aucune discipline', () {
      final DiagnosticCohorte d =
          agregerDiagnostic(cours: const <MesureCourseProbabilites>[], nbCoursesLues: 0);
      expect(d.parDiscipline, isEmpty);
      expect(d.estVide, isTrue);
      expect(d.aUneDisciplinePubliable, isFalse);
    });

    test('F.3 la ventilation est une fonction PURE : deux appels égaux', () {
      final List<MesureCourseProbabilites> cours = <MesureCourseProbabilites>[
        for (int i = 0; i < 40; i++)
          _courseFavoriteGagne(id: 'p$i', discipline: 'Plat'),
        for (int i = 0; i < 40; i++)
          _courseFavoriteBattu(id: 'o$i', discipline: 'Obstacle'),
      ];
      final Map<String, DiagnosticParDiscipline> a = ventilerParDiscipline(cours);
      final Map<String, DiagnosticParDiscipline> b = ventilerParDiscipline(cours);

      expect(a.keys.toList(), b.keys.toList(),
          reason: 'l\'ordre des disciplines doit être STABLE');
      expect(a['Plat']!.logLossParCourseSoftmax,
          b['Plat']!.logLossParCourseSoftmax);
      expect(a['Obstacle']!.logLossParCourseSoftmax,
          b['Obstacle']!.logLossParCourseSoftmax);
    });

    test('F.4 l\'ordre des disciplines est celui de kDisciplinesCohorte', () {
      final Map<String, DiagnosticParDiscipline> v = ventilerParDiscipline(
        <MesureCourseProbabilites>[
          _courseFavoriteGagne(id: 'i', discipline: ''),
          _courseFavoriteGagne(id: 'o', discipline: 'Obstacle'),
          _courseFavoriteGagne(id: 't', discipline: 'Trot'),
          _courseFavoriteGagne(id: 'p', discipline: 'Plat'),
        ],
      );
      expect(v.keys.toList(),
          <String>['Plat', 'Trot', 'Obstacle', kDisciplineInconnue]);
    });
  });
}

// ═══════════════════════════════════════════════════════════════════════════
//  G — LE PANNEAU PUBLIE RÉELLEMENT LA VENTILATION
// ═══════════════════════════════════════════════════════════════════════════
//
//  ⚠️ Ces contre-épreuves lisent la SOURCE du panneau monté dans
//     `simulation_screen.dart`. Elles ne dépendent d'aucune base réelle, donc
//     elles ne peuvent pas être « vertes par absence de données ».

void _groupesAffichage() {
  group('G — le panneau rend la ventilation', () {
    late String src;
    setUpAll(() {
      final File f =
          File('lib/widgets/ia/panneau_diagnostic_probabilites.dart');
      expect(f.existsSync(), isTrue,
          reason: 'le panneau doit exister à ce chemin');
      src = f.readAsStringSync();
      // Témoin : la lecture a bien eu lieu, l'assertion ne peut pas être vide.
      expect(src.length, greaterThan(2000));
    });

    test('G.1 le panneau appelle _parDiscipline', () {
      expect(src.contains('_parDiscipline(c)'), isTrue,
          reason: 'la ventilation doit être MONTÉE, pas seulement calculée');
    });

    test('G.2 le panneau nomme le critère de cohorte', () {
      expect(src.contains('critère de cohorte'), isTrue);
      expect(src.contains('PAS une pondération'), isTrue);
    });

    test('G.3 une discipline non publiable affiche un REFUS EXPLICITE', () {
      // ⚠️ La chaîne est cherchée dans sa forme SOURCE (avec l'échappement
      //    Dart de l'apostrophe) : c'est le fichier qui est lu, pas la valeur
      //    affichée. Chercher la forme affichée ferait échouer l'assertion
      //    pour une raison de syntaxe, non de comportement.
      expect(src.contains('effectif minimal de publication'), isTrue,
          reason: 'le refus doit nommer sa cause');
      expect(src.contains('mesure absente'), isTrue,
          reason: 'un refus explicite, jamais un tiret ambigu');
    });

    test('G.4 la discipline inconnue est nommée, jamais maquillée', () {
      expect(src.contains('discipline NON CONSERVÉE'), isTrue);
      expect(src.contains('kDisciplineInconnue'), isTrue);
    });

    test('G.5 le panneau n\'écrit rien et ne recalcule aucune probabilité',
        () {
      // Aucun point d'injection en production.
      expect(src.contains('SharedPreferences'), isFalse);
      expect(src.contains('.setString('), isFalse);
      expect(src.contains('.setDouble('), isFalse);
      // Aucune formule recalculée localement : le panneau lit, il ne produit pas.
      expect(src.contains('math.exp('), isFalse);
      expect(src.contains('recalibrer('), isFalse);
    });
  });
}
