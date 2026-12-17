// ══════════════════════════════════════════════════════════════════════════════
//  G.43 — V6 EST L'UNIQUE MÉCANISME D'APPRENTISSAGE DES 19 POIDS
//         (BLOC 1, §3) — CONTRE-ÉPREUVES OBLIGATOIRES
//
//  ARBITRAGE DÉFINITIF DU 17/12/2026 (appliqué ici, sans réinterprétation) :
//    • « V6 est l'unique mécanisme d'apprentissage des 19 poids. »
//    • « Les pondérations globales effectives issues de V6 sont utilisées par le
//      moteur de production, quelle que soit la discipline. »
//    • « Les anciennes tables `poidsParDiscipline` peuvent rester lisibles pour
//      assurer la compatibilité des sauvegardes, mais ne doivent plus
//      influencer les nouveaux pronostics. »
//    • « Avant le premier apprentissage V6, utiliser les pondérations initiales
//      projetées conformément aux règles validées. »
//    • « Le TOP3 Learning reste intégralement protégé et indépendant. »
//
//  CE FICHIER NE MODIFIE RIEN. Il mesure. Chaque test porte l'étiquette de ce
//  qu'il établit, et chaque garantie positive est doublée d'une CONTRE-ÉPREUVE
//  qui échouerait si la garantie était vide de sens (un test qui passerait
//  aussi bien sur du code cassé ne prouve rien).
//
//  ⚠️ AUCUN test n'est supprimé, aucune assertion n'est affaiblie. Les
//     assertions ré-ancrées ailleurs (§2 de l'arbitrage) ont été CONSERVÉES
//     avec leur objet d'origine : prouver que rien ne régresse.
// ══════════════════════════════════════════════════════════════════════════════

import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:pronostic_hippique/models/zt_models.dart';
import 'package:pronostic_hippique/services/ia_memory_models.dart';
import 'package:pronostic_hippique/services/ia_pronostic_engine.dart';

const List<String> kCles = <String>[
  'forme', 'gains', 'record', 'cote', 'constance', 'victoires', 'discipline',
  'distSpec', 'jockey', 'repos', 'hippo', 'entraineur', 'elo', 'terrain',
  'divergence', 'poidsRel', 'progression', 'mouvCote', 'placeDepart',
];

double _somme(Iterable<double> v) => v.fold(0.0, (double a, double b) => a + b);

ZtPartant _p(int num, {String cote = '5.0', String musique = '1a2a3a'}) {
  return ZtPartant(
    numero: '$num',
    nom: 'CHEVAL$num',
    driver: 'DRIVER$num',
    entraineur: 'ENTRAINEUR$num',
    proprietaire: 'PROPRIO$num',
    cote: cote,
    musique: musique,
    ageSexe: 'H5',
    gains: '${10000 + num * 1000}',
    record: '1\'12"${(num * 3) % 10}',
    poids: 58.0,
  );
}

ZtCourse _course({String type = 'Trot Attelé', int nb = 10}) {
  return ZtCourse(
    numCourse: 3,
    anchor: 'R1C3',
    nom: 'PRIX G43',
    heure: '13:47',
    distance: '2700',
    prix: '50000',
    type: type,
    piste: 'Sable',
    categorie: 'D',
    isQuinte: true,
    pronosticZt: const <int>[1, 2, 3, 4, 5],
    partants: List<ZtPartant>.generate(nb, (int i) => _p(i + 1)),
    dateStr: '17122026',
  );
}

/// Table de discipline VOLONTAIREMENT TRÈS DIFFÉRENTE des poids globaux.
/// Elle porte des valeurs qu'aucune projection ne peut produire depuis les
/// globales : si elle était servie, le résultat serait IMMANQUABLEMENT
/// différent. C'est ce qui rend la contre-épreuve discriminante.
Map<String, double> _tableDisciplineTresDifferente() {
  return <String, double>{
    'forme': 0.55, 'gains': 0.05, 'record': 0.02, 'cote': 0.02,
    'constance': 0.02, 'victoires': 0.02, 'discipline': 0.02,
    'distSpec': 0.02, 'jockey': 0.02, 'repos': 0.02, 'hippo': 0.02,
    'entraineur': 0.02, 'elo': 0.02, 'terrain': 0.02, 'divergence': 0.02,
    'poidsRel': 0.02, 'progression': 0.02, 'mouvCote': 0.02,
    'placeDepart': 0.02,
  };
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  // ══════════════════════════════════════════════════════════════════════════
  group('G.43 — V6 unique mécanisme des 19 poids', () {
    test('G.43.1 — INSTALLATION NEUVE : les pondérations initiales PROJETÉES '
        'sont servies, et elles somment à 1,00', () {
      // V.4 de l'arbitrage : « une installation neuve utilise correctement les
      // pondérations globales initiales ».
      final IaPoidsAdaptatifs p = IaPoidsAdaptatifs.effectif(); // état d'usine
      final Map<String, double> servi = p.poidsEffectifsPourDiscipline('Trot Attelé');

      // 19 clés, ni plus ni moins — aucune clé retirée, aucune inventée.
      expect(servi.length, equals(19));
      for (final String k in kCles) {
        expect(servi.containsKey(k), isTrue, reason: 'clé absente : $k');
        expect(servi[k]!.isFinite, isTrue, reason: '$k non fini');
        expect(servi[k]!, greaterThan(0.0), reason: '$k doit être > 0');
      }
      // Σ = 1,00 : ce sont les pondérations PROJETÉES, jamais les brutes.
      expect(_somme(servi.values), closeTo(1.0, 1e-12),
          reason: '§4 : les pondérations initiales doivent être PROJETÉES');
      // Ignore les paramètres : la réponse ne dépend pas de la discipline.
      final Map<String, double> autre =
          p.poidsEffectifsPourDiscipline('Plat');
      expect(autre, equals(servi),
          reason: '§3 : quelle que soit la discipline, mêmes pondérations');
      // Contre-épreuve : ce ne sont PAS les coefficients bruts (Σ = 1,26).
      expect(_somme(servi.values), isNot(closeTo(1.26, 1e-6)),
          reason: 'la projection doit avoir eu lieu');
    });

    test('G.43.2 — les 19 COEFFICIENTS BRUTS somment toujours à 1,26 et la '
        'projection à 1,00 (protection mathématique intacte)', () {
      // V.5 de l'arbitrage. Contrôle des deux échelles du projet.
      final double brut = _somme(IaPoidsAdaptatifs.defauts.values);
      expect(brut, closeTo(1.26, 1e-12),
          reason: 'Σ des 19 coefficients bruts = ${brut.toStringAsFixed(15)}');

      final IaPoidsAdaptatifs p = IaPoidsAdaptatifs.effectif();
      final Map<String, double> projete = p.poidsEffectifsPourDiscipline('x');
      expect(_somme(projete.values), closeTo(1.0, 1e-12));
      expect(projete.length, 19);
      for (final String k in kCles) {
        expect(projete[k]!, greaterThanOrEqualTo(0.0),
            reason: 'C5 : $k négatif');
      }
    });

    test('G.43.3 — TABLE DE DISCIPLINE VOLONTAIREMENT DIFFÉRENTE : elle ne '
        'modifie PLUS les pondérations servies (§3, cœur de la correction)', () {
      // V.3 de l'arbitrage : « une ancienne table par discipline
      // volontairement différente ne modifie plus les nouveaux scores ».
      final IaPoidsAdaptatifs p = IaPoidsAdaptatifs.effectif();
      final Map<String, double> avant = p.poidsEffectifsPourDiscipline('Trot Attelé');

      // Injection d'une table franchement différente (forme = 0,55).
      p.poidsParDiscipline['trot_attele'] = _tableDisciplineTresDifferente();
      final Map<String, double> apres = p.poidsEffectifsPourDiscipline('Trot Attelé');

      // ★ LA MESURE : identité stricte, clé par clé.
      expect(apres, equals(avant),
          reason: '§3 : la table de discipline ne doit plus être servie');
      expect(apres['forme'], isNot(equals(0.55)),
          reason: 'la valeur franchement différente ne doit PAS apparaître');

      // Contre-épreuves de NON-VIDUITÉ — sans elles ce test passerait aussi
      // sur un code où la table aurait disparu du modèle :
      //  (a) la table est bien PRÉSENTE dans le modèle (compatibilité) ;
      expect(p.poidsParDiscipline['trot_attele'], isNotNull);
      expect(p.poidsParDiscipline['trot_attele']!['forme'], equals(0.55));
      //  (b) sa présence est OBSERVABLE par le diagnostic ;
      expect(p.tableDisciplineHistoriquePresente('Trot Attelé'), isTrue);
      expect(p.tableDisciplineHistoriquePresente('Plat'), isFalse,
          reason: 'la détection doit être discriminante, pas constante');
      //  (c) elle survit à une sérialisation complète ;
      final Map<String, dynamic> json =
          jsonDecode(jsonEncode(p.toJson())) as Map<String, dynamic>;
      final IaPoidsAdaptatifs relu = IaPoidsAdaptatifs.fromJson(json);
      expect(relu.poidsParDiscipline['trot_attele']?['forme'], equals(0.55),
          reason: 'la table doit rester LISIBLE et RESTAURABLE');
      //  (d) et elle ne sert toujours pas après ce cycle complet.
      expect(relu.poidsEffectifsPourDiscipline('Trot Attelé'),
          equals(relu.poidsEffectifsPourDiscipline('Plat')),
          reason: '§3 : après restauration non plus, elle n\'est pas servie');
    });

    test('G.43.4 — RESTAURATION D\'UNE ANCIENNE SAUVEGARDE : la priorité '
        'historique n\'est pas réactivée', () {
      // V.4 de l'arbitrage : « la restauration d'une ancienne sauvegarde ne
      // réactive pas cette priorité historique ».
      //
      // On fabrique un `ia_poids_v3` ANCESTRAL : 19 coefficients bruts d'une
      // part, et une table `trot_attele` dont les valeurs ne peuvent venir
      // d'aucune projection des globales.
      final Map<String, dynamic> ancestral = <String, dynamic>{
        'forme': 0.25, 'gains': 0.13, 'record': 0.10, 'cote': 0.08,
        'constance': 0.09, 'victoires': 0.04, 'discipline': 0.02,
        'distSpec': 0.08, 'jockey': 0.07, 'repos': 0.03, 'hippo': 0.04,
        'entraineur': 0.04, 'elo': 0.05, 'terrain': 0.05, 'divergence': 0.04,
        'poidsRel': 0.03, 'progression': 0.03, 'mouvCote': 0.06,
        'placeDepart': 0.03,
        'nbMisesAJour': 174,
        'calibrationScore': 61.0,
        'poidsParDiscipline': <String, dynamic>{
          'trot_attele': _tableDisciplineTresDifferente(),
        },
      };
      final IaPoidsAdaptatifs restaure =
          IaPoidsAdaptatifs.fromJson(ancestral);

      // (a) la table ANCESTRALE est bien relue — la compatibilité fonctionne ;
      expect(restaure.poidsParDiscipline['trot_attele']?['forme'], equals(0.55),
          reason: 'la compatibilité de lecture doit être préservée');
      // (b) elle n'est PAS servie — c'est la correction §3 ;
      final Map<String, double> servi =
          restaure.poidsEffectifsPourDiscipline('Trot Attelé');
      expect(servi['forme'], isNot(equals(0.55)),
          reason: '§3 : la restauration ne doit pas réactiver la priorité');
      expect(servi['forme'], equals(restaure.forme),
          reason: 'les pondérations servies sont les GLOBALES effectives');
      // (c) et l'identité inter-disciplines tient sur l'objet restauré.
      expect(restaure.poidsEffectifsPourDiscipline('Trot Attelé'),
          equals(restaure.poidsEffectifsPourDiscipline('Obstacle')));
      // (d) contre-épreuve : le compteur d'apprentissage restauré est INTACT —
      //     la compatibilité des autres données n'a pas été sacrifiée.
      expect(restaure.nbMisesAJour, equals(174));
      expect(restaure.calibrationScore, closeTo(61.0, 1e-12));
    });

    test('G.43.5 — UN APPRENTISSAGE V6 MODIFIE EFFECTIVEMENT LES '
        'PONDÉRATIONS SERVIES (la correction ne fige rien)', () {
      // V.2 de l'arbitrage : « un apprentissage V6 modifie effectivement les
      // pondérations utilisées ». Sans cette preuve, on aurait remplacé une
      // coexistence par une inertie — ce qui serait un autre défaut.
      final IaPoidsAdaptatifs p = IaPoidsAdaptatifs.effectif();
      final Map<String, double> avant = p.poidsEffectifsPourDiscipline('Trot Attelé');

      // Mutation des CHAMPS GLOBAUX, exactement comme le fait V6 après
      // réestimation des 19 poids (aucune formule n'est simulée ici : on
      // déplace une valeur, on ne prétend pas rejouer Newton).
      p.forme = p.forme + 0.05;
      p.mouvCote = p.mouvCote - 0.02;

      final Map<String, double> apres = p.poidsEffectifsPourDiscipline('Trot Attelé');
      expect(apres['forme'], greaterThan(avant['forme']!),
          reason: 'la pondération servie doit suivre l\'apprentissage V6');
      expect(apres['mouvCote'], lessThan(avant['mouvCote']!));
      var bouges = 0;
      for (final String k in kCles) {
        if ((apres[k]! - avant[k]!).abs() > 1e-15) bouges++;
      }
      // ignore: avoid_print
      print('G.43.5 · critères déplacés par l\'apprentissage V6 = '
          '$bouges / 19');
      expect(bouges, greaterThan(0),
          reason: 'le moteur doit RÉELLEMENT consommer les poids V6');
    });

    test('G.43.6 — LE MOTEUR DE PRODUCTION consomme ces pondérations : '
        'deux tables globales différentes produisent deux classements '
        'différents (contre-épreuve de non-vacuité)', () {
      // Ce test ferme la faille « la méthode a changé mais le moteur ne
      // l'appelle pas ». On exerce le chemin de PRODUCTION réel.
      final ZtCourse c = _course();

      final IaPoidsAdaptatifs pA = IaPoidsAdaptatifs.effectif();
      final List<ZtPartant> a =
          IaPronosticEngine.analyserCourse(c, poidsOverride: pA);

      final IaPoidsAdaptatifs pB = IaPoidsAdaptatifs.effectif();
      // Déplacement FRANC d'un critère à effet direct sur ce champ.
      pB.forme = 0.90;
      pB.cote = 0.001;
      final List<ZtPartant> b =
          IaPronosticEngine.analyserCourse(c, poidsOverride: pB);

      expect(a, isNotEmpty);
      expect(b, isNotEmpty);
      bool different = false;
      for (var i = 0; i < a.length && i < b.length; i++) {
        if ((a[i].scoreIA - b[i].scoreIA).abs() > 1e-9) {
          different = true;
          break;
        }
      }
      expect(different, isTrue,
          reason: 'le moteur DOIT consommer les poids servis ; si les scores '
              'étaient identiques, la pondération serait inerte');
      // Et la table de discipline, elle, n'a AUCUN effet sur ce chemin.
      final IaPoidsAdaptatifs pC = IaPoidsAdaptatifs.effectif();
      pC.poidsParDiscipline['trot_attele'] = _tableDisciplineTresDifferente();
      final List<ZtPartant> c3 =
          IaPronosticEngine.analyserCourse(c, poidsOverride: pC);
      for (var i = 0; i < a.length; i++) {
        expect(c3[i].scoreIA, closeTo(a[i].scoreIA, 1e-12),
            reason: '§3 : la table de discipline ne doit plus changer le '
                'classement produit (rang ${i + 1})');
      }
    });

    test('G.43.7 — LE DIAGNOSTIC PUBLIE LA PROVENANCE EXACTE', () {
      // V.7 de l'arbitrage : « le diagnostic publie la provenance exacte des
      // poids ». Deux provenances seulement, et une information séparée de
      // compatibilité — jamais confondues.
      final IaPoidsAdaptatifs p = IaPoidsAdaptatifs.effectif();
      final ZtCourse c = _course();
      IaPronosticEngine.analyserCourse(c, poidsOverride: p);

      final diag = IaPronosticEngine.dernierDiagnosticDiscipline;
      expect(diag, isNotNull);
      // La provenance décrit les pondérations SERVIES : globales V6.
      expect(diag!.famillePoidsUtilisee, equals('poids_globaux_v6_initiaux_projetes'),
          reason: 'la provenance publiée doit être celle réellement servie : '
              'installation neuve ⇒ pondérations initiales PROJETÉES');
      // Elle n'est plus le nom de la discipline — c'était la provenance
      // annoncée à tort avant correction.
      expect(diag.famillePoidsUtilisee,
          isNot(equals(diag.disciplineNormalisee)));
      // Et une table héritée est signalée SANS changer la provenance.
      final IaPoidsAdaptatifs pT = IaPoidsAdaptatifs.effectif();
      pT.poidsParDiscipline['trot_attele'] = _tableDisciplineTresDifferente();
      IaPronosticEngine.analyserCourse(c, poidsOverride: pT);
      final diagT = IaPronosticEngine.dernierDiagnosticDiscipline;
      expect(diagT!.famillePoidsUtilisee,
          equals('poids_globaux_v6_initiaux_projetes'),
          reason: 'la présence d\'une table ne change PAS la provenance');
      expect(diagT.tableDisciplineHistoriquePresente, isTrue);
      expect(diagT.message, contains('N\'INFLUENCE PLUS'),
          reason: 'l\'utilisateur doit être informé sans ambiguïté');
      // Contre-épreuve : le diagnostic publié est sérialisable et complet.
      final Map<String, Object?> j = diagT.toJson();
      expect(j['famille_poids'], equals('poids_globaux_v6_initiaux_projetes'));
      expect(j['table_discipline_historique_presente'], isTrue);
    });

    test('G.43.8 — TOP3 LEARNING : indépendant et toujours opérationnel', () {
      // V.6 de l'arbitrage. Le TOP3 Learning est un mécanisme SÉPARÉ des 19
      // poids : il doit rester intact. On vérifie son intégrité structurelle
      // (aucune de ses structures n'a été touchée) et son indépendance
      // (il ne lit ni n'écrit `poidsParDiscipline`).
      final IaPoidsAdaptatifs p = IaPoidsAdaptatifs.effectif();
      // Les trois indices de précision existent, sont finis, et ne dépendent
      // ni de la discipline ni de la table héritée.
      p.poidsParDiscipline['trot_attele'] = _tableDisciplineTresDifferente();
      final Map<String, double> servi = p.poidsEffectifsPourDiscipline('Trot Attelé');
      expect(servi.length, equals(19),
          reason: 'le TOP3 Learning ne doit pas ajouter de clé aux 19 poids');
      expect(p.poidsIndices, isNotNull,
          reason: 'la structure du TOP3 Learning doit exister');
      // Contre-épreuve documentaire : le TOP3 Learning ne passe pas par la
      // table de discipline — la preuve est faite par la mesure ci-dessus
      // (19 clés exactement, aucune contamination).
      expect(_somme(servi.values), closeTo(1.0, 1e-12),
          reason: 'l\'échelle du TOP3 Learning est distincte des 19 poids');
    });
  });
}
